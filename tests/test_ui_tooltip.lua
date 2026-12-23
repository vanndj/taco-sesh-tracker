-- The live window's hover tooltip: one card per stat earned this session.
local AD, SG = 529, 730

local function setup(level)
    return function(m)
        m.level = level or 20
        m.xp, m.xpMax = 61400, 180000
        m.honor = { quantity = 3129, maxQuantity = 25000 }
        m.factions = {
            [AD] = { name = "Argent Dawn", standing = 5180, reaction = 5, low = 3000, high = 9000 },
            [SG] = { name = "Stormpike Guard", standing = 14400, reaction = 6, low = 9000, high = 21000 },
        }
    end
end

local function start(level, played)
    local ns = boot(setup(level))
    local s = ns.Session:Current()
    s.played = played or 3600
    return ns, s.stats, s
end

local function hover(ns)
    local f = ns.LiveWindow.frame
    f:GetScript("OnEnter")(f)
    return ns.LiveTooltip
end

local function shown(ns) return ns.LiveTooltip.frame ~= nil and ns.LiveTooltip.frame:IsShown() end

local function everything(ns, st)
    st.xp.quest, st.xp.kill, st.xp.other, st.kills = 48200, 41100, 700, 212
    st.honor, st.honorKills, st.killingBlows, st.rankPoints = 352, 48, 10, 150
    ns:Fire("REP", SG, "Stormpike Guard", 1125)
    local g = st.gold
    g.vendor, g.quest, g.loot, g.mail, g.other, g.spent = 41000, 18000, 8600, 797, 300, 14500
    st.jumps, st.jumpStreak = 1234, 17
end

test("cards show only for what was earned, in a fixed order", function()
    local ns, st = start()
    st.gold.loot = 100; hover(ns)
    eq(table.concat(tipCards(ns), ","), "gold")
    ns:Fire("REP", AD, "Argent Dawn", 10); st.honor = 5; ns.LiveWindow:Refresh()
    eq(table.concat(tipCards(ns), ","), "honor,rep,gold")
    st.xp.kill = 10; ns.LiveWindow:Refresh()
    eq(table.concat(tipCards(ns), ","), "xp,honor,rep,gold")
    ok(tipText(ns):find("Taco Sesh | Played 1h 0m", 1, true))
    ok(tipText(ns):find("Click for history, right-click for options", 1, true))
    ok(not tipText(ns):find("Nothing earned"))
end)

test("each thing that counts as honor or gold opens its card", function()
    for _, key in ipairs({ "honor", "honorKills", "killingBlows", "rankPoints" }) do
        local ns, st = start(); st[key] = 1; hover(ns)
        eq(table.concat(tipCards(ns), ","), "honor", key)
    end
    for _, key in ipairs({ "loot", "vendor", "quest", "mail", "other", "spent" }) do
        local ns, st = start(); st.gold[key] = 1; hover(ns)
        eq(table.concat(tipCards(ns), ","), "gold", key)
    end
end)

test("nothing earned says so, with the footer", function()
    local ns = start(20, 30); hover(ns)
    eq(#tipCards(ns), 0)
    eq(tipText(ns), "Taco Sesh | Played 30s\nNothing earned yet\nNumbers show up as you play.\nClick for history, right-click for options")
end)

test("the experience card: sources above zero, mobs killed and time to level", function()
    local ns, st = start()
    st.xp.quest, st.xp.kill, st.kills = 48200, 41100, 212; hover(ns)
    eq(tipCard(ns, "xp"), "Experience | +89,300\n89,300/hr | The only session with XP\n61,400 / 180,000 | Level 21 in 1h 19m\n"
        .. "Quests | 48,200\nKills | 41,100\nMobs killed | 212 | 212/hr")
    st.kills, st.xp.quest, st.xp.other = 0, 0, 5; ns.LiveWindow:Refresh()
    local tip = tipCard(ns, "xp")
    ok(not tip:find("Mobs killed")); ok(not tip:find("Quests")); ok(tip:find("Other | 5", 1, true))
end)

test("experience at max level has no goal", function()
    local ns, st = start(60); st.xp.quest = 100; hover(ns)
    eq(tipCard(ns, "xp"), "Experience | +100\n100/hr | The only session with XP\nQuests | 100")
    eq(ns.LiveTooltip.cards.xp.track:IsShown(), false)
end)

test("honor goal: time to the cap, the cap reached, and no goal when unreadable", function()
    local ns, st = start(); st.honor = 258; hover(ns)
    local card = ns.LiveTooltip.cards.honor
    ok(tipCard(ns, "honor"):find("3,129 / 25,000 | Cap in 84h 46m", 1, true), tipCard(ns, "honor"))
    eq(card.track:IsShown(), true); ok(math.abs(card.bar[1]._width - 210 * 3129 / 25000) < 1)
    mock.honor.quantity = 25000; ns.LiveWindow:Refresh()
    ok(tipCard(ns, "honor"):find("25,000 / 25,000 | Cap reached", 1, true))
    ok(card.goalRight:GetText():find("|cffffc45cCap reached", 1, true)); eq(card.bar[1]._width, 210)
    mock.honor = nil; ns.LiveWindow:Refresh()
    ok(not tipCard(ns, "honor"):find("Cap")); eq(card.track:IsShown(), false); eq(card.bar[1]:IsShown(), false)
end)

test("a goal without a rate shows a dash for the time", function()
    local ns, st = start(20, 40); st.honor, st.xp.kill = 50, 50
    ns:Fire("REP", AD, "Argent Dawn", 10); hover(ns)
    ok(tipCard(ns, "xp"):find("Level 21 in —", 1, true), tipCard(ns, "xp"))
    ok(tipCard(ns, "honor"):find("Cap in —", 1, true))
    ok(tipCard(ns, "rep"):find("Honored in —", 1, true), tipCard(ns, "rep"))
    local lost = start(); lost:Fire("REP", AD, "Argent Dawn", -100); hover(lost)
    ok(tipCard(lost, "rep"):find("Honored in —", 1, true))
end)

test("reputation is named after the top faction, in its bar color", function()
    local ns = start()
    ns:Fire("REP", AD, "Argent Dawn", 40); ns:Fire("REP", SG, "Stormpike Guard", -1106); hover(ns)
    local card = ns.LiveTooltip.cards.rep
    eq(tipCard(ns, "rep"), "Stormpike Guard | -1,106\n-1,106/hr | The only session with this rep\nHonored 5,400 / 12,000 | Revered in —\nArgent Dawn | +40 | 40/hr")
    eq(card.bar[1]._color[1], 0.6)
    ok(card.total:GetText():find("|cffff7f7f", 1, true)); ok(card.rate:GetText():find("|cffff7f7f", 1, true))
    ok(card.lines[1].value:GetText():find("|cff1eff00", 1, true))
    local path; for _, t in ipairs(mock.textures) do path = path or tostring(t):find("Achievement_Reputation_01") end; ok(path)
end)

test("the highest standing is a full bar and just its name; unreadable is no goal", function()
    local ns = boot(function(m)
        setup()(m)
        m.factions[AD] = { name = "Argent Dawn", standing = 42500, reaction = 8, low = 42000, high = 42999 }
    end)
    ns.Session:Current().played = 3600
    ns:Fire("REP", AD, "Argent Dawn", 500); hover(ns)
    local card = ns.LiveTooltip.cards.rep
    eq(tipCard(ns, "rep"), "Argent Dawn | +500\n500/hr | The only session with this rep\nExalted"); eq(card.bar[1]._width, 210)
    mock.factions[AD] = nil; ns.LiveWindow:Refresh()
    eq(tipCard(ns, "rep"), "Argent Dawn | +500\n500/hr | The only session with this rep"); eq(card.track:IsShown(), false)
end)

test("gold earned: sources stacked and marked, then what isn't counted, then the net", function()
    local ns, st = start()
    local g = st.gold
    g.vendor, g.quest, g.loot, g.mail, g.spent = 41000, 18000, 8600, 797, 14500; hover(ns)
    local card = ns.LiveTooltip.cards.gold
    local D = ns.HistoryData
    eq(tipCard(ns, "gold"), table.concat({
        "Gold earned | " .. plain(D.Full("gold", 67600)),
        plain(D.Full("gold", 67600)) .. "/hr | The only session with gold",
        "Vendor | " .. plain(D.Full("gold", 41000)),
        "Quests | " .. plain(D.Full("gold", 18000)),
        "Looted | " .. plain(D.Full("gold", 8600)),
        "Mail | " .. plain(D.Full("gold", 797)),
        "Spent | " .. plain(D.Full("gold", 14500)),
        "Net | " .. plain(D.Signed("gold", 53897)),
    }, "\n"))
    ok(card.total:GetText():find("^%d"), "gold earned is white and unsigned")
    local total = 0
    for i, part in ipairs(D.Parts(st, "gold")) do
        eq(card.bar[i]:IsShown(), true); eq(card.bar[i]._color[1], part.color[1]); total = total + card.bar[i]._width
        eq(card.lines[i].square:IsShown(), true); eq(card.lines[i].square._color[1], part.color[1])
    end
    ok(math.abs(total - 210) < 0.01)
    eq(card.lines[4].square:IsShown(), false)
    eq(card.goalLeft:IsShown(), false); eq(card.goalRight:IsShown(), false)
    ok(card.lines[6].value:GetText() ~= "" and card.lines[6].value:IsShown())
end)

test("one gold source has no bar or square, and no net when it matches", function()
    local ns, st = start(); st.gold.vendor = 500; hover(ns)
    local card = ns.LiveTooltip.cards.gold
    eq(tipCard(ns, "gold"), "Gold earned | " .. plain(ns.HistoryData.Full("gold", 500)) .. "\n"
        .. plain(ns.HistoryData.Full("gold", 500)) .. "/hr | The only session with gold\nVendor | " .. plain(ns.HistoryData.Full("gold", 500)))
    eq(card.track:IsShown(), false); eq(card.bar[1]:IsShown(), false); eq(card.lines[1].square:IsShown(), false)
end)

test("only spending: nothing earned to compare, and a red net", function()
    local ns, st = start(); st.gold.spent = 500; hover(ns)
    local card = ns.LiveTooltip.cards.gold
    eq(plain(card.compare:GetText()), "")
    ok(tipCard(ns, "gold"):find("Net | -", 1, true)); ok(card.lines[2].value:GetText():find("|cffff7f7f", 1, true))
end)

-- Three saved hours of play before the current one.
local function withPast()
    local ns, st, s = start(20, 5400)
    for i = 1, 3 do
        local r = { start = mock.clock - i * 86400, played = 3600, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
        r.stop = r.start + 3600
        r.stats.xp.kill, r.stats.honor, r.stats.gold.loot = 1000 * i, 100 * i, 200 * i
        r.stats.rep[SG] = { name = "Stormpike Guard", net = 300 * i }
        -- A run of its own must not count as one of the sessions.
        r.runs[1] = { name = "Farm", kind = "manual", start = r.start, played = 600, stats = ns.Stats.Copy(r.stats) }
        ns.char.sessions[i] = r
    end
    return ns, st, s
end

local TABS = { "xp", "honor", "rep", "gold" }

local function sameAsHistory(ns)
    local H = ns.History
    if not (H.frame and H.frame:IsShown()) then H:Toggle() end
    for _, tab in ipairs(TABS) do
        H:SetTab(tab); H:Refresh()
        local first = H.record.lines[1]
        eq(first:IsShown(), true, tab); eq(plain(ns.LiveTooltip.cards[tab].compare:GetText()), plain(first:GetText()), tab)
        ok(plain(first:GetText()):find("usual"), tab)
    end
end

test("each rate is compared with the usual, as the history window does it", function()
    local ns, st = withPast()
    st.xp.kill, st.honor, st.gold.loot = 9000, 100, 700; ns:Fire("REP", SG, "Stormpike Guard", 1125)
    hover(ns)
    sameAsHistory(ns)
end)

test("below the usual reads the same in both", function()
    local ns, st = withPast()
    st.xp.kill, st.honor, st.gold.loot = 30, 3, 7; ns:Fire("REP", SG, "Stormpike Guard", 9)
    hover(ns)
    ok(plain(ns.LiveTooltip.cards.xp.compare:GetText()):find("below usual"))
    sameAsHistory(ns)
end)

test("a stat first earned while the tooltip is open still counts in its own usual", function()
    local ns, st = withPast(); st.gold.loot = 700; hover(ns)
    st.xp.kill, st.honor = 9000, 100; ns:Fire("REP", SG, "Stormpike Guard", 1125); ns.LiveWindow:Refresh()
    sameAsHistory(ns)
end)

test("saved records are read once, when the tooltip opens", function()
    local ns, st = withPast(); st.xp.kill = 100
    local calls, entries = 0, ns.HistoryData.Entries
    ns.HistoryData.Entries = function(...) calls = calls + 1; return entries(...) end
    hover(ns); ns.LiveWindow:Refresh(); ns.LiveWindow:Refresh()
    eq(calls, 1)
    ns.LiveTooltip:Hide(); hover(ns); eq(calls, 2)
    ns.Session:NewSession(); ns.LiveWindow:Refresh(); eq(calls, 3)
end)

test("a short session: a dash under a minute, then too short to compare", function()
    local ns, st, s = start(20, 40); st.honor = 50; hover(ns)
    ok(tipCard(ns, "honor"):find("— | Too short to compare", 1, true), tipCard(ns, "honor"))
    s.played = 300; ns.LiveWindow:Refresh()
    ok(tipCard(ns, "honor"):find("600/hr | Too short to compare", 1, true), tipCard(ns, "honor"))
end)

test("a refresh updates the numbers and creates nothing", function()
    local ns, st = start(); st.gold.loot = 100; hover(ns)
    local made = mock.created
    everything(ns, st)
    for i = 1, 9 do ns:Fire("REP", 100 + i, "Faction " .. i, 100 - i) end
    ns.LiveWindow:Refresh()
    eq(#tipCards(ns), 5); ok(tipCard(ns, "honor"):find("+352", 1, true))
    st.honor = 400; Tick(1)
    ok(tipCard(ns, "honor"):find("+400", 1, true))
    ns.LiveTooltip:Hide(); hover(ns)
    eq(mock.created, made)
end)

test("the frame is its own, on top, clamped, and takes no mouse", function()
    local ns, st = start(); everything(ns, st)
    eq(ns.LiveTooltip.frame, nil); local tip = hover(ns)
    eq(tip.frame:GetName(), "TacoSeshTooltip"); eq(tip.frame._strata, "TOOLTIP"); eq(tip.frame._clamped, true)
    eq(tip.frame._mouse, false); eq(tip.frame._width, 290)
    for _, card in pairs(tip.cards) do eq(card.frame._mouse, false) end
    eq(#mock.tooltip, 0)
end)

test("it sits below the window, or above when there is no room", function()
    local ns, st = start(); st.gold.loot = 1
    local f = ns.LiveWindow.frame
    local tip = hover(ns)
    local p = tip.frame._points[1]
    eq(p[1], "TOP"); eq(p[2], f); eq(p[3], "BOTTOM"); eq(p[5], -4)
    f._bottom = 50; ns.LiveWindow:Refresh(); p = tip.frame._points[1]
    eq(p[1], "BOTTOM"); eq(p[3], "TOP"); eq(p[5], 4); eq(#tip.frame._points, 1)
    f._bottom = 600; ns.LiveWindow:Refresh(); eq(tip.frame._points[1][1], "TOP")
end)

test("it hides on leave, drag, the menu and with the window", function()
    local ns, st = start(); st.gold.loot = 1
    local f = ns.LiveWindow.frame
    hover(ns); eq(shown(ns), true); f:GetScript("OnLeave")(f); eq(shown(ns), false)
    hover(ns); f:GetScript("OnDragStart")(f); eq(shown(ns), false)
    hover(ns); ns.LiveWindow:OpenMenu(f); eq(shown(ns), false)
    hover(ns); ns.LiveWindow:Toggle(); eq(shown(ns), false); ns.LiveWindow:Toggle()
    ns.LiveWindow:Refresh(); eq(shown(ns), false, "a refresh must not bring it back")
end)

test("everything fits on a 768 high screen", function()
    local ns, st = start(20, 5400); everything(ns, st)
    for i = 1, 5 do ns:Fire("REP", 100 + i, "Faction " .. i, 100 - i) end
    local tip = hover(ns)
    eq(#tipCards(ns), 5); ok(tip.frame._height <= 768, tip.frame._height)
    for i = 6, 12 do ns:Fire("REP", 100 + i, "Faction " .. i, 5) end
    ns.LiveWindow:Refresh(); ok(tip.frame._height <= 768, tip.frame._height)
end)

test("the per hour figure is only a little bigger than the rest", function()
    local ns, st = start(); st.honor = 50
    eq(hover(ns).cards.honor.rate._fontSize, 15)
end)

test("a row is as tall as the bigger of its two fonts", function()
    local ns, st = start(); st.honor = 50
    local tip = hover(ns)
    local card = tip.cards.honor
    card.compare._fontSize, tip.played._fontSize = 26, 26
    ns.LiveWindow:Refresh()
    ok(card.compare._height >= 29, "rate line: " .. card.compare._height)
    ok(tip.played._height >= 29, "header: " .. tip.played._height)
    ok(card.goalLeft._points[1][3] <= card.compare._points[1][3] - card.compare._height, "the goal moves down")
end)

---------------------------------------------------------------------------
-- Text never runs into its neighbour, however wide the player's font is.
---------------------------------------------------------------------------
local function texts(tip)
    local groups = { { tip.title, tip.played, tip.empty, tip.hint, tip.footer } }
    for _, card in pairs(tip.cards) do
        local g = { card.name, card.total, card.rate, card.compare, card.goalLeft, card.goalRight }
        for _, line in ipairs(card.lines) do
            g[#g + 1], g[#g + 2], g[#g + 3] = line.label, line.value, line.rate
        end
        groups[#groups + 1] = g
    end
    return groups
end

local function box(fs)
    if not fs:IsShown() or (fs:GetText() or "") == "" then return nil end
    local p = fs._points[1]
    return { x = p[2], y = -p[3], right = p[2] + fs._width, bottom = -p[3] + fs._height, text = plain(fs:GetText()) }
end

local function noOverlap(tip)
    for i, group in ipairs(texts(tip)) do
        local width = i == 1 and 290 or 260
        local boxes = {}
        for _, fs in ipairs(group) do boxes[#boxes + 1] = box(fs) end
        for a, one in ipairs(boxes) do
            ok(one.x >= 0 and one.right <= width, "outside: " .. one.text)
            for b = a + 1, #boxes do
                local two = boxes[b]
                ok(one.right <= two.x or two.right <= one.x or one.bottom <= two.y or two.bottom <= one.y,
                    one.text .. " overlaps " .. two.text)
            end
        end
    end
end

test("no text overlaps, with normal or wide fonts", function()
    local ns, st = start(20, 5400); everything(ns, st)
    ns:Fire("REP", 101, "The Extraordinarily Long Named Expeditionary Force of Theramore", 9000)
    ns:Fire("REP", AD, "Argent Dawn and Every Last One of Their Many Friends", 20)
    local tip = hover(ns)
    noOverlap(tip)
    for _, group in ipairs(texts(tip)) do
        for _, fs in ipairs(group) do fs._fontSize = 22 end
    end
    ns.LiveWindow:Refresh()
    noOverlap(tip)
    for key, card in pairs(tip.cards) do eq(ns.Widgets.IsCut(card.total), false, key .. " total is cut") end
end)
