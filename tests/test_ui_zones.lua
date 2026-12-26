-- The Zones page of the history window: one session's zones, and those of all that the top row covers.
local DAY = 86400
local function text(fs) return plain(fs:GetText()) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end
local function hasNot(s, what) ok(not s:find(what, 1, true), "\"" .. what .. "\" in:\n" .. s) end
local function page(H) return listText(H.breakdown) end
local function hover(H, label)
    for _, row in ipairs(H.breakdown.rows) do
        if row:IsVisible() and text(row.label) == label then row:GetScript("OnEnter")(row); return plain(table.concat(mock.tooltip, "\n")), row end
    end
    error("no row " .. label, 2)
end

local NAMES = { [1] = "Durotar", [2] = "Mulgore", [3] = "Tanaris", [4] = "Winterspring" }

-- A closed session. `zones` in the closed form; its totals are their sum. `f`: runs, and other fields.
local function session(ns, start, zones, f)
    local s = { start = start, stop = start + 3600, played = 0, away = 0, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {}, zones = zones }
    for _, v in pairs(zones or { "3600 0 100" }) do
        local n = {}
        for word in v:gmatch("%S+") do n[#n + 1] = tonumber(word) end
        s.played, s.away, s.stats.xp.kill = s.played + (n[1] or 0), s.away + (n[2] or 0), s.stats.xp.kill + (n[3] or 0)
        s.stats.gold.loot, s.stats.lootValue = s.stats.gold.loot + (n[6] or 0), s.stats.lootValue + (n[7] or 0) - (n[6] or 0)
    end
    for k, v in pairs(f or {}) do s[k] = v end
    return s
end

local function open(sessions)
    local ns = boot()
    for k, v in pairs(NAMES) do ns.db.zoneNames[k] = v end
    for i, s in ipairs(sessions(ns)) do ns.char.sessions[i] = s end
    ns.History:Toggle(); ns.History:Select(2)
    return ns, ns.History
end

test("a session's zones, best first, with the time beside each rate", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 1000 10 1", [2] = "1800 600 1000", [3] = "599 0 5000", travel = "120" }) } end)
    H:SetTab("xp"); H.pages.zones:Click(); eq(H.pages.zones.active:IsShown(), true)
    eq(page(H), "XP per hour by zone\nMulgore | 30m | 3,000\nDurotar | 1h 0m | 1,000\nUnder 10 active minutes\nTanaris | 9m | 30,050\nElsewhere\nTravel | 2m | 0")
    local tip = hover(H, "Mulgore"); has(tip, "10min AFK"); has(tip, "Experience: 1,000, 3,000/hr"); has(tip, "Mobs killed: 0"); has(tip, "Deaths: 0")
    has(hover(H, "Tanaris"), "Too short to rank"); has(hover(H, "Travel"), "Flights")
end)

test("the gold tab ranks by farm value, and a stat without zones greys them and keeps the choice", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 9 0 0 100 300", [2] = "3600 0 0 0 0 200 200" }) } end)
    H.pages.zones:Click(); H:SetTab("gold")
    has(page(H), "Farm value per hour by zone\nDurotar | 1h 0m | 3"); has(hover(H, "Mulgore"), "Gold earned: 2")
    H:SetTab("honor"); eq(H.pages.zones:IsShown(), true); eq(H.pages.zones:IsEnabled(), false); eq(H.pages.breakdown.active:IsShown(), true); eq(H.pages.zones.active:IsShown(), false)
    hasNot(page(H), "Durotar"); H.pages.zones:GetScript("OnEnter")(H.pages.zones); has(plain(table.concat(mock.tooltip, "\n")), "Only experience and gold are kept by zone.")
    H.pages.zones:Click(); eq(H.pages.breakdown.active:IsShown(), true); hasNot(page(H), "by zone")
    H:SetTab("xp"); eq(H.pages.zones:IsEnabled(), true); eq(H.pages.zones.active:IsShown(), true); has(page(H), "Durotar | 1h 0m | 9")
end)

test("the auction value is in the tooltip while its setting is on", function()
    local ns, H = open(function(ns)
        local s = session(ns, time() - DAY, { [1] = "3600 0 9 0 0 0 100 500" }); s.stats.auctionValue = 500
        return { s, session(ns, time() - 2 * DAY, { [1] = "3600 0 5 0 0 0 100" }) }
    end)
    H.pages.zones:Click(); has(hover(H, "Durotar"), "Farm value (auction): 5")
    H:GoRange(); eq(H.pages.zones.active:IsShown(), true); has(hover(H, "Durotar"), "recorded for 1h 0m of it")
    ns.db.settings.showAuctionValue = false; H:Refresh(); hasNot(hover(H, "Durotar"), "auction")
end)

test("a session from before says so, and never shows zero", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY) } end)
    H.pages.zones:Click(); eq(page(H), "Zones\nNot recorded for this session.")
    ns:Fire("XP", "kill", 50); H:GoRange(); H:SetRange("week"); H:Refresh(); eq(text(H.bar.steps.range.label), "7 days (2 sessions)")
    has(page(H), "XP per hour by zone\nRecorded in 1 of 2 sessions that earned XP."); hasNot(page(H), "Not recorded")
    H:SetRange("all"); ns.char.current.zones = nil; H:Refresh(); eq(text(H.bar.steps.range.label), "All time (2 sessions)"); eq(page(H), "Zones\nNot recorded for these sessions.")
end)

test("runs and what wasn't recorded are listed apart from the zones", function()
    local ns, H = open(function(ns)
        local s = session(ns, time() - DAY, { [1] = "3600 0 1000" }); s.played, s.stats.xp.kill = 3600 + 1800 + 300, 1000 + 700 + 5
        s.runs[1] = { name = "Deadmines", kind = "dungeon", start = s.start, stop = s.stop, played = 1800, away = 0, stats = ns.Stats.New() }; s.runs[1].stats.xp.kill = 700
        return { s }
    end)
    H:SetTab("xp"); H.pages.zones:Click()
    has(page(H), "Elsewhere\nInstance runs | 30m | 1,400\nNot recorded | 5m | 60")
    H:Select(3); eq(H.pages.zones:IsShown(), false); eq(H.pages.breakdown.active:IsShown(), true); H:Select(2); eq(H.pages.zones.active:IsShown(), true)
end)

test("the range's zones follow its days and its characters", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 1000" }), session(ns, time() - 20 * DAY, { [1] = "3600 0 3000", [2] = "3600 0 10" }) } end)
    local other = session(ns, time() - DAY, { [3] = "7200 0 9000" }); other.zones[4] = "50 0 1"
    ns.db.characters["Player-2"] = { name = "Corin", guid = "Player-2", owner = "Player-2", class = "MAGE", sessions = { other } }
    local CAP = "Only the sessions that earned XP are counted."
    local function count() return text(H.bar.steps.range.label) end
    local first = ns.char.sessions[1]
    first.runs[1] = { name = "Deadmines", kind = "dungeon", start = first.start, stop = first.stop, played = 1800, away = 0, stats = ns.Stats.New() }
    H:SetTab("xp"); H.pages.zones:Click(); H:GoRange()
    eq(count(), "All time (3 sessions)"); eq(page(H), "XP per hour by zone\n" .. CAP .. "\nDurotar | 2h 0m | 2,000\nMulgore | 1h 0m | 10\nElsewhere\nInstance runs | 30m | 0") 
    H:SetRange("week"); eq(count(), "7 days (2 sessions)"); has(page(H), CAP .. "\nDurotar | 1h 0m | 1,000"); hasNot(page(H), "Mulgore")
    H:SetCharacter("*"); has(page(H), "Tanaris | 2h 0m | 4,500\nDurotar"); has(page(H), "Under 10 active minutes\nWinterspring")
    H:SetWhat("dungeon"); eq(H.pages.zones:IsEnabled(), false); eq(H.pages.breakdown.active:IsShown(), true); hasNot(page(H), "by zone")
    H.pages.zones:GetScript("OnEnter")(H.pages.zones); has(plain(table.concat(mock.tooltip, "\n")), "Zones are kept for whole sessions.")
    H:SetWhat(); eq(H.pages.zones.active:IsShown(), true); has(page(H), "Tanaris")
    H:SetCharacter(ns.playerKey); H:ClearFilter(); eq(H.pages.zones.active:IsShown(), true); eq(count(), "All time (3 sessions)"); hasNot(page(H), "Tanaris")
end)

test("archived sessions count in the range's zones", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 1000" }), session(ns, time() - 20 * DAY, { [1] = "3600 0 3000" }), session(ns, time() - 21 * DAY) } end)
    ns.Totals.Trim(ns.char, 0); H:Refresh(); eq(#ns.char.sessions, 0)
    H:SetTab("xp"); H:GoRange(); H.pages.zones:Click(); eq(text(H.bar.steps.range.label), "All time (4 sessions)")
    has(page(H), "XP per hour by zone\nRecorded in 2 of 3 sessions that earned XP."); has(page(H), "\nDurotar | 2h 0m | 2,000")
    H:SetRange("week"); has(page(H), "Durotar | 1h 0m | 1,000")
end)

test("a range that only the archive fits has the zones too", function()
    local ns, H = open(function(ns) return { session(ns, time() - 3 * DAY, { [1] = "3600 0 1000" }) } end)
    ns.Totals.Trim(ns.char, 0); ns.db.characters["Player-2"] = { name = "Corin", class = "MAGE", sessions = {}, archive = ns.char.archive }
    H:SetCharacter("Player-2"); eq(H.selected, nil); eq(H.pages.zones:IsVisible(), true); H.pages.zones:Click(); H:SetTab("xp")
    has(page(H), "Durotar | 1h 0m | 1,000")
end)

test("the running session's zones keep counting", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 1000" }) } end)
    ns.db.zoneNames[2], mock.maps[2], mock.uiMap = "Mulgore", { "Mulgore", 3, 12 }, 2
    FireEvent("ZONE_CHANGED_NEW_AREA"); H:Select(1); H:SetTab("xp"); H.pages.zones:Click(); Tick(660); ns:Fire("XP", "kill", 500); Tick(1)
    has(page(H), "Mulgore | 11m | 2,727")
    H:GoRange(); has(page(H), "Mulgore | 11m | 2,727\nDurotar | 1h 0m | 1,000")
    local kept = H.view.cache.zones; ns:Fire("XP", "kill", 500); Tick(1); eq(H.view.cache.zones, kept); has(page(H), "Mulgore | 11m | 5,455")
end)

test("reading the zones changes nothing saved, in every theme", function()
    local ns, H = open(function(ns) return { session(ns, time() - DAY, { [1] = "3600 0 1000", [2] = "30", x = "5" }), session(ns, time() - 2 * DAY) } end)
    local s = ns.char.sessions[1]; local zones = s.zones
    for _, key in ipairs({ "forever", "blizzard", "classic", "alliance", "horde", "mage", "default" }) do
        ns.Theme:SetTheme(key); eq(ns.Theme:ActiveKey(), key); H:Select(2); H:ClearFilter(); H.pages.zones:Click(); has(page(H), "Durotar"); H:Select(2); has(page(H), "Durotar")
        for _, key in ipairs({ "breakdown", "zones" }) do eq(H.pages[key]:IsVisible(), true) end
    end
    eq(s.zones, zones); eq(zones[1], "3600 0 1000"); eq(zones[2], "30"); eq(ns.char.sessions[2].zones, nil)
end)

test("the pages fit over the middle column", function()
    local ns, H = open(function(ns)
        local s = session(ns, time() - DAY, { [1] = "3600" })
        s.runs[1] = { name = "Deadmines", kind = "dungeon", start = s.start, stop = s.stop, played = 1800, away = 0, stats = ns.Stats.New() }
        return { s }
    end)
    for _, pair in ipairs({ { 2, "zones", "run" }, { 3, "run", "zones" } }) do
        H:Select(pair[1]); eq(H.pages[pair[3]]:IsShown(), false)
        local right = 0
        for _, key in ipairs({ "breakdown", pair[2] }) do
            local b = H.pages[key]; eq(b:IsVisible(), true, key); right = math.max(right, b._points[1][2] + b._width); eq(b.label:IsTruncated(), false, key)
        end
        ok(right <= 248 + 267, "ends at " .. right)
    end
end)

test("an auction value that only the session has makes no empty row", function()
    local ns, H = open(function(ns)
        local s = session(ns, time() - DAY, { [1] = "3600 0 9" }); s.stats.auctionValue, s.played = 0, 5400
        s.runs[1] = { name = "Deadmines", kind = "dungeon", start = s.start, stop = s.stop, played = 1800, away = 0, stats = ns.Stats.New() }
        return { s }
    end)
    H.pages.zones:Click(); has(page(H), "Instance runs"); hasNot(page(H), "Not recorded")
end)
