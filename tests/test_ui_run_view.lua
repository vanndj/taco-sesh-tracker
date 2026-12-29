-- While a manual run is on, the live window and its tooltip show the run's own numbers.
local AD = 529

local function setup(level)
    return function(m)
        m.level = level or 20
        m.xp, m.xpMax = 4630, 9263
        m.honor = { quantity = 3129, maxQuantity = 25000 }
        m.factions = { [AD] = { name = "Argent Dawn", standing = 5180, reaction = 5, low = 3000, high = 9000 } }
    end
end

local function cur(ns) return ns.Session:Current() end
local function run(ns) return ns.Session:ActiveRun() end

local function earn(ns, n)
    n = n or 1
    ns:Fire("XP", "kill", 1000 * n); ns:Fire("GOLD", "loot", 50000 * n); ns:Fire("HONOR", 100 * n)
    ns:Fire("HONOR_KILL", 1); ns:Fire("KILLING_BLOW", 1); ns:Fire("DEATH"); ns:Fire("KILL", "C-1")
    ns:Fire("LOOT", "[a]", 2, 3); ns:Fire("REP", AD, "Argent Dawn", 40 * n)
    ns.LiveWindow:Refresh()
end

-- An hour of play with one of everything, five times over.
local function busy(level, setting)
    local ns = boot(setup(level))
    if setting then ns.db.settings.live.hero = setting end
    for _ = 1, 5 do earn(ns) end
    Tick(3600)
    ns.LiveWindow:Refresh()
    return ns, ns.LiveWindow.lines
end

local function start(ns, name)
    ns.Session:StartRun(name or "Felwood", "manual")
    ns.LiveWindow:Refresh()
end

local function text(fs) return fs:IsShown() and plain(fs:GetText()) or "" end

local function bottom(L) return text(L.kills) .. "|" .. text(L.deaths) .. "|" .. text(L.loot) .. "|" .. text(L.notable) end

-- Everything under the run's line.
local function card(ns)
    local L, out = ns.LiveWindow.lines, {}
    for _, name in ipairs({ "hero", "heroUnit", "ttlLabel", "ttl", "gained", "gainedInfo", "honor", "honorRate",
        "repName", "repNet", "repRate", "gold", "net", "kills", "deaths", "loot", "notable" }) do
        out[#out + 1] = text(L[name])
    end
    return table.concat(out, ";")
end

test("right after play the window is empty, and the clock stays the session's", function()
    local ns, L = busy()
    local clock = text(L.time)
    start(ns)
    eq(text(L.hero), "—"); eq(text(L.heroUnit), "XP / hr"); eq(text(L.ttl), "—")
    eq(text(L.barText), "4,630 / 9,263 (49%)", "the bar is the character's")
    eq(L.honor:IsShown(), false); eq(L.repName:IsShown(), false)
    eq(bottom(L):gsub("%s", ""), "0||0|")
    ok(text(L.gold):find("^—"), text(L.gold)); ok(text(L.net):find("Net +0", 1, true), text(L.net))
    eq(text(L.time), clock)
end)

test("the run's numbers only; paused they stand still; stopped the session's come back", function()
    local ns, L = busy()
    start(ns)
    Tick(600); earn(ns, 2)
    eq(text(L.hero), "12,000", "2000 XP in 10 minutes")
    eq(text(L.ttl), "23m")
    ok(text(L.honor):find("Honor +200", 1, true), text(L.honor)); eq(text(L.honorRate), "1,200/hr")
    eq(text(L.repNet), "+80"); eq(text(L.repRate), "480/hr")
    ok(text(L.kills):find("^%s*1 +1 KB"), text(L.kills))
    eq(text(L.deaths):gsub("%s", ""), "1"); eq(text(L.loot):gsub("%s", ""), "2"); eq(text(L.notable), "1 notable")

    ns.Session:PauseRun()
    local before = card(ns)
    Tick(600); earn(ns)
    eq(card(ns), before)
    ns.Session:ResumeRun()
    Tick(600); earn(ns)
    eq(text(L.notable), "2 notable"); eq(text(L.repNet), "+120")

    ns.Session:StopRun(); ns.LiveWindow:Refresh()
    eq(text(L.notable), "8 notable"); eq(text(L.repNet), "+360"); eq(text(L.loot):gsub("%s", ""), "16")
end)

test("the compact view's rate is the run's", function()
    local ns, L = busy()
    ns.LiveWindow:SetCompact(true)
    start(ns)
    ok(text(L.compactRight):find("—", 1, true), text(L.compactRight))
    Tick(600); earn(ns)
    eq(text(L.compactRight), "6k XP/hr")
    ns.Session:StopRun(); ns.LiveWindow:Refresh()
    ok(text(L.compactLeft) ~= "6k XP/hr")
end)

test("at max level the run's farm value leads, and its gold where that wasn't recorded", function()
    local ns, L = busy(60)
    start(ns)
    eq(text(L.heroUnit), "farm / hr"); eq(text(L.hero), "—")
    ns.Session:ActiveRun().stats.lootValue = nil; ns.LiveWindow:Refresh()
    eq(text(L.heroUnit), "gold / hr"); eq(text(L.hero), "—"); eq(text(L.ttl), "+0")
    Tick(600); earn(ns)
    ok(text(L.ttl):find("%+5"), text(L.ttl))
end)

local function menuChoices(ns)
    local out = {}
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do
        if item.text == "Big number" then
            for _, c in ipairs(item.choices) do out[c.text] = { off = c.disabled, on = c.checked() } end
        end
    end
    return out
end

test("a pin with nothing in the run falls back, greys, and comes back", function()
    for _, pin in ipairs({ "honor", "rep" }) do
        local ns, L = busy(20, pin)
        start(ns)
        eq(text(L.heroUnit), "XP / hr", pin)
        local choices = menuChoices(ns)
        local name = pin == "rep" and "Reputation" or "Honor"
        eq(choices[name].off, true, pin); eq(choices.Automatic.on, true, pin)
        eq(ns.db.settings.live.hero, pin)
        Tick(600); earn(ns)
        ok(text(L.heroUnit):find(pin .. " / hr"), text(L.heroUnit))
        eq(menuChoices(ns)[name].off, false)
        eq(menuChoices(ns)[name].on, true)
    end
end)

test("a battleground earlier in the session leaves the run the notable loot", function()
    local ns, L = busy()
    ns.Session:StartRun("Warsong Gulch", "battleground")
    run(ns).result = "win"
    ns.Session:StopRun(); ns.LiveWindow:Refresh()
    ok(text(L.notable):find("1 won"), text(L.notable))
    start(ns)
    eq(text(L.notable), "")
    earn(ns)
    eq(text(L.notable), "1 notable")
    ns.Session:StopRun(); ns.LiveWindow:Refresh()
    eq(text(L.notable), "6 notable") -- the newest run is the manual one
end)

test("a reload keeps the run's view; a new session ends the run", function()
    local ns = busy()
    start(ns); Tick(600); earn(ns)
    ns = relog(0)
    ns.LiveWindow:Refresh()
    eq(text(ns.LiveWindow.lines.repNet), "+40")
    ns.Session:NewSession()
    eq(run(ns), nil)
    ns.LiveWindow:Refresh()
    eq(ns.LiveWindow.lines.repName:IsShown(), false)
    Tick(120); earn(ns, 2)
    eq(text(ns.LiveWindow.lines.repNet), "+80")
end)

test("a dungeon or raid that ends a manual run shows its own numbers, a battleground the session's", function()
    for _, case in ipairs({ { "The Deadmines", "party", true }, { "Molten Core", "raid", true }, { "Warsong Gulch", "pvp" } }) do
        local ns, L = busy()
        start(ns); earn(ns)
        mock.inInstance, mock.instanceType, mock.instanceName = true, case[2], case[1]
        FireEvent("PLAYER_ENTERING_WORLD")
        ns.LiveWindow:Refresh()
        ok(run(ns).kind ~= "manual", case[1])
        ok(ns.LiveWindow:Shown() == (case[3] and run(ns) or cur(ns)), case[1])
        if case[3] then eq(L.repName:IsShown(), false); eq(text(L.hero), "—"); Tick(60); ns:Fire("LOOT", "[a]", 12, 3); earn(ns, 6); ns:Fire("LOOT", "[a]", -2, 3); ns.LiveWindow:Refresh() end
        eq(text(L.repNet), "+240", case[1]); eq(text(L.loot):gsub("%s", ""), "12", case[1])
    end
end)

test("the window's height follows the rows, in every theme", function()
    local ns = busy()
    for _, t in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(t.key)
        local full = ns.LiveWindow.frame:GetHeight()
        start(ns)
        local empty = ns.LiveWindow.frame:GetHeight()
        ok(empty < full + 19, t.key) -- the run's line in, the honor and reputation rows out
        ns.Session:StopRun(); ns.LiveWindow:Refresh()
        eq(ns.LiveWindow.frame:GetHeight(), full, t.key)
    end
end)

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function hover(ns)
    local f = ns.LiveWindow.frame
    f:GetScript("OnEnter")(f)
    return ns.LiveTooltip
end

-- Saved runs of an earlier session: 1000 XP an hour each, under `name`.
local function past(ns, name, n)
    local r = { start = mock.clock - 86400, played = 7200, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
    r.stop = r.start + 7200
    for i = 1, n or 2 do
        local x = { name = name, kind = "manual", start = r.start, stop = r.start + 3600, played = 3600, away = 0, stats = ns.Stats.New() }
        x.stats.xp.kill = 1000
        r.runs[i] = x
    end
    table.insert(ns.char.sessions, 1, r)
end

test("the tooltip shows the run, and the session's time on a line of its own", function()
    local ns = busy()
    hover(ns)
    ok(tipText(ns):find("^Taco Sesh | Played 1h 0m, 5 deaths"), tipText(ns))
    start(ns)
    local tip = tipText(ns)
    ok(tip:find("^Felwood | Played 0s\nSession played 1h 0m\nNothing earned yet"), tip)
    Tick(600); earn(ns)
    tip = tipText(ns)
    ok(tip:find("^Felwood | Played 10m, 1 death\nSession played 1h 10m\n"), tip)
    ok(tipCard(ns, "xp"):find("Experience | +1,000\n6,000/hr", 1, true), tipCard(ns, "xp"))
    ok(tipCard(ns, "rep"):find("Argent Dawn | +40", 1, true))
    ok(not tip:find("session with"), tip); ok(not tip:find("usual"), tip)
    ns.Session:StopRun(); ns.LiveWindow:Refresh()
    ok(tipText(ns):find("^Taco Sesh | Played 1h 10m"), tipText(ns))
    ok(not tipText(ns):find("Session played"), tipText(ns))
end)

test("the run is compared with earlier runs of its name, and a rename changes that at once", function()
    local ns = busy()
    past(ns, "Felwood"); past(ns, "Winterspring", 0)
    hover(ns)
    start(ns, "Herbs")
    Tick(3600); earn(ns, 2)
    eq(plain(ns.LiveTooltip.cards.xp.compare:GetText()), "")
    ns.Session:RenameRun(run(ns), "Felwood")
    local compare = plain(ns.LiveTooltip.cards.xp.compare:GetText())
    eq(compare, "50% above usual") -- 2000 against (1000 + 1000 + 2000) / 3 hours
    ok(tipText(ns):find("^Felwood | "), tipText(ns))
    ns = relog(0)
    hover(ns)
    eq(plain(ns.LiveTooltip.cards.xp.compare:GetText()), "50% above usual")
end)

test("a short run with earlier ones says it is too short to compare", function()
    local ns = busy()
    past(ns, "Felwood")
    start(ns); Tick(120); earn(ns); hover(ns)
    eq(plain(ns.LiveTooltip.cards.xp.compare:GetText()), "Too short to compare")
end)

test("the honor card of a run counts no battlegrounds", function()
    local ns = busy()
    ns.Session:StartRun("Warsong Gulch", "battleground")
    run(ns).result = "win"
    ns.Session:StopRun()
    start(ns); earn(ns); hover(ns)
    ok(not tipCard(ns, "honor"):find("Battlegrounds"), tipCard(ns, "honor"))
end)

test("the minimap tooltip stays the session's", function()
    local ns = busy()
    local before = ns.MinimapButton:TooltipLines()
    start(ns)
    local after = plain(table.concat(ns.MinimapButton:TooltipLines(), "\n"))
    for _, line in ipairs(before) do ok(after:find(plain(line), 1, true), line) end
end)

test("the settings dropdown greys what the run has nothing of, as the menu does", function()
    local ns = busy(20, "honor")
    start(ns)
    local greyed
    for _, init in ipairs(mock.settings.initializers) do
        if init.customMenuGenerator then
            local radios = {}
            local root = {}
            function root:CreateRadio(label)
                local radio = { enabled = true }
                function radio:SetEnabled(on) self.enabled = on end
                radios[label] = radio
                return radio
            end
            function root:CreateButton() return root end
            init.customMenuGenerator(nil, root)
            if radios.Honor then greyed = not radios.Honor.enabled end
        end
    end
    eq(greyed, true)
    eq(menuChoices(ns).Honor.off, true)
end)

test("a long run name keeps a line of its own, and one short earlier run is not compared with", function()
    local ns = busy()
    past(ns, "The long way round Felwood again", 1)
    start(ns, "The long way round Felwood again")
    Tick(30); earn(ns); hover(ns)
    local tip = ns.LiveTooltip
    eq(plain(tip.cards.xp.compare:GetText()), "Too short to compare")
    ok(tip.title._width >= tip.title:GetStringWidth(), "name cut")
    ns.char.sessions[1].runs[1].played = 30
    tip:Hide(); hover(ns)
    eq(plain(tip.cards.xp.compare:GetText()), "")
end)
