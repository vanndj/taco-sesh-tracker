-- Whose record is whose: names, finding the player's record by GUID, taking over old records, and
-- joining a character that was split in two when the client stopped giving a realm name.
local HOUR, DAY = 3600, 86400
local LONG, LONGER = "Maximiliana", "Featherstonehaugh-Cholmondeley"

local function text(fs) return plain(fs:GetText()) end
local function hover(frame) frame:GetScript("OnEnter")(frame); return plain(table.concat(mock.tooltip, "\n")) end
local function has(s, what) ok(s:find(what, 1, true), "no \"" .. what .. "\" in:\n" .. s) end

local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

local function dump(v)
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. dump(x) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

local function stats(honor)
    return { xp = { kill = 0, quest = 0, other = 0 }, gold = { loot = 0, vendor = 0, quest = 0, mail = 0, other = 0, spent = 0 },
        kills = 0, loot = { count = 0, notable = {} }, honor = honor or 0, honorKills = 0, killingBlows = 0, rankPoints = 0, rep = {}, jumps = 0, jumpStreak = 0 }
end

local function session(start, level, honor)
    return { start = start, stop = start + HOUR, played = HOUR, startLevel = level, endLevel = level, stats = stats(honor), runs = {} }
end

-- Logs in with these saved characters. `who`: name, surname, class, level, guid of the player.
local function login(characters, who, opts)
    return boot(function(m)
        m.realm, m.playerName, m.surname, m.class, m.level = "", "Corin", "Rivers", "PALADIN", 60
        for k, v in pairs(who or {}) do m[k] = v end
        if characters then _G.TacoSeshDB = { version = 2, characters = characters } end
    end, opts)
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------
test("first name and surname are saved at login, and a new record goes by its GUID", function()
    local ns = login()
    eq(ns.char.name, "Corin"); eq(ns.char.surname, "Rivers"); eq(ns.char.guid, "Player-1"); eq(ns.playerKey, "Player-1")
    eq(ns.Characters.Name(ns.playerKey, ns.char), "Corin Rivers")
end)

test("a rename shows at the next login, and at once when the game says so", function()
    local ns = login(); local char = ns.char
    ns.History:Toggle(); eq(text(ns.History.bar.character.label), "Corin Rivers  Level 60")
    mock.surname = "Lake"; FireEvent("UNIT_NAME_UPDATE", "target"); eq(char.surname, "Rivers")
    FireEvent("UNIT_NAME_UPDATE", "player"); eq(char.surname, "Lake"); Tick(1); eq(text(ns.History.bar.character.label), "Corin Lake  Level 60")
    mock.playerName, mock.surname = "Jack", "Hill"; ns = relog(60)
    eq(ns.char, char); eq(ns.char.name, "Jack"); eq(ns.char.surname, "Hill"); eq(count(ns.db.characters), 1)
end)

test("hidden, missing and unloaded names never replace a saved one", function()
    local ns = login(); local char = ns.char
    local function same() eq(ns.char, char); eq(char.name, "Corin"); eq(char.surname, "Rivers") end
    for _, bad in ipairs({ "", "  ", "Unknown", "secret", "nil" }) do
        mock.playerName = bad == "secret" and mock.secret() or bad ~= "nil" and bad or nil; ns = relog(60); same()
        mock.playerName = "Corin"
        if bad ~= "Unknown" then mock.surname = bad == "secret" and mock.secret() or bad ~= "nil" and bad or nil end
        ns = relog(60); same(); mock.surname = "Rivers"
    end
    mock.playerName, mock.surname = "Jack", nil; ns = relog(60); same() -- never half of each
    FireEvent("UNIT_NAME_UPDATE", mock.secret()); same()
end)

test("a surname that comes late is read when the world appears, or when the game says so", function()
    local ns = login(nil, nil, { noWorld = true }); ns.char.surname = nil; FireEvent("PLAYER_ENTERING_WORLD", true, false); eq(ns.char.surname, "Rivers")
    ns = boot(function(m) m.playerName, m.surname = "Corin", nil end); eq(ns.char.name, "Corin"); eq(ns.char.surname, nil)
    eq(ns.Characters.Name(ns.playerKey, ns.char), "Corin")
    mock.surname = "Rivers"; FireEvent("UNIT_NAME_UPDATE", "player"); eq(ns.char.surname, "Rivers")
end)

test("a client without UnitNameUnmodified still gives a name", function()
    ResetMock(); local ns = login(); UnitNameUnmodified = nil; ns.char.name, ns.char.surname = nil, nil
    FireEvent("UNIT_NAME_UPDATE", "player"); eq(ns.char.name, "Corin")
end)

---------------------------------------------------------------------------
-- Finding the record
---------------------------------------------------------------------------
test("two characters with the same first name each have their own data", function()
    local ns = login(); local first = ns.char; ns.Session:Current().stats.honor = 5
    mock.playerGUID, mock.surname, mock.level = "Player-2", "Lake", 12; ns = relog(60); local second = ns.char
    ok(first ~= second); eq(ns.Session:Current().stats.honor, 0); eq(#second.sessions, 0); eq(second.surname, "Lake"); eq(count(ns.db.characters), 2)
    mock.playerGUID, mock.surname, mock.level = "Player-1", "Rivers", 60; ns = relog(60)
    eq(ns.char, first); eq(ns.Session:Current().stats.honor, 5); eq(first.level, 60); eq(second.level, 12); eq(count(ns.db.characters), 2)
end)

test("a character made again under the same full name starts anew, and both can be told apart", function()
    local ns = login(); local old = ns.char
    mock.playerGUID, mock.level = "Player-2", 1; ns = relog(60)
    ok(ns.char ~= old); eq(#ns.char.sessions, 0); eq(old.surname, "Rivers")
    local list = ns.HistoryData.Characters(ns.db.characters)
    eq(list[1].name, "Corin Rivers (level 60)"); eq(list[2].name, "Corin Rivers (level 1)"); eq(list[2].title, "Corin Rivers")
end)

test("a record from 0.20.0 is found by its GUID and keeps its key", function()
    local old = { guid = "Player-1", class = "PALADIN", level = 60, lastSeen = 1600000000, sessions = { session(1599990000, 60, 7) } }
    local ns = login({ ["Corin-"] = old })
    eq(ns.char, old); eq(ns.playerKey, "Corin-"); eq(old.surname, "Rivers"); eq(count(ns.db.characters), 1)
    -- 0.20.0 looks for this key, and reads these fields
    eq(TacoSeshDB.characters["Corin-"], old); eq(TacoSeshDB.version, 2); eq(#old.sessions, 1); eq(old.guid, "Player-1")
end)

test("a record with another GUID is never opened, whatever its name", function()
    local other = { guid = "Player-7", owner = "Player-7", class = "PALADIN", level = 10, sessions = { session(1600000000, 10, 7) } }
    local before = dump(other); local ns = login({ ["Corin-"] = other })
    ok(ns.char ~= other); eq(ns.playerKey, "Player-1"); eq(dump(other), before)
end)

test("a second record that 0.20.0 made doesn't replace the one under the GUID", function()
    local ns = login(); local char = ns.char
    TacoSeshDB.characters["Corin-"] = { guid = "Player-1", class = "PALADIN", level = 60, lastSeen = time() + 500, sessions = { session(time() + 100, 60) } }
    ns = relog(2 * HOUR); eq(ns.char, char); eq(#TacoSeshDB.characters["Corin-"].sessions, 1)
    -- without one under the GUID, the one played last
    ns = login({ ["Corin-A"] = { guid = "Player-1", sessions = {}, lastSeen = 5 }, ["Corin-B"] = { guid = "Player-1", sessions = {}, lastSeen = 9 }, ["Corin-C"] = { guid = "Player-1", sessions = {} } })
    eq(ns.playerKey, "Corin-B")
end)

-- 0.20.0 opens a record by first name, and writes the GUID and class of whoever it is over the old ones.
test("a record that a namesake opened in 0.20.0 goes back to its own character", function()
    local mine = { guid = "Player-1", class = "PALADIN", level = 60, lastSeen = 1600000000, sessions = { session(1599990000, 60, 7) } }
    local ns = login({ ["Corin-"] = mine }); eq(ns.char, mine)
    mine.guid, mine.class, mine.level = "Player-2", "MAGE", 5
    mock.playerGUID, mock.surname, mock.class, mock.level = "Player-2", "Lake", "MAGE", 5; ns = relog(60)
    ok(ns.char ~= mine); eq(ns.playerKey, "Player-2"); eq(mine.surname, "Rivers")
    mock.playerGUID, mock.surname, mock.class, mock.level = "Player-1", "Rivers", "PALADIN", 60; ns = relog(60)
    eq(ns.char, mine); eq(mine.guid, "Player-1"); eq(mine.class, "PALADIN"); eq(mine.level, 60); eq(count(ns.db.characters), 2)
end)

test("that also holds for a character that hasn't logged in since", function()
    local mine = { guid = "Player-1", class = "PALADIN", level = 60, sessions = { session(1599990000, 60, 7) } }
    local lake = { playerGUID = "Player-2", surname = "Lake" }
    local ns = login({ ["Corin-"] = mine }, lake); ok(ns.char ~= mine)
    mine.guid = "Player-2"; ns = relog(60); eq(ns.playerKey, "Player-2"); eq(mine.guid, "Player-1")
    mock.playerGUID, mock.surname = "Player-1", "Rivers"; ns = relog(60); eq(ns.char, mine)
end)

test("a record made while the GUID was hidden is found again, beside a namesake's", function()
    local other = { guid = "Player-7", class = "PALADIN", level = 10, sessions = {} }
    local ns = login({ ["Corin-"] = other }, { playerGUID = "" }); local char = ns.char; ok(char ~= other); eq(char.guid, nil)
    mock.playerGUID = "Player-1"; ns = relog(60); eq(ns.char, char); eq(char.guid, "Player-1"); eq(count(ns.db.characters), 2)
end)

test("an old record without a GUID is taken over by a character it fits", function()
    local old = { class = "PALADIN", level = 5, sessions = { session(1600000000, 5) } }
    local ns = login({ ["Corin-"] = old }); eq(ns.char, old); eq(old.guid, "Player-1"); eq(old.surname, "Rivers"); eq(old.level, 60)
    ns = relog(60); eq(ns.char, old); eq(count(ns.db.characters), 1)
    ns = login({ ["Corin-SomeRealm"] = { class = "PALADIN", level = 60, sessions = {} } }); eq(ns.playerKey, "Corin-SomeRealm")
end)

test("an old record that may be someone else's is left alone", function()
    local function refused(what, old, key)
        old.sessions = old.sessions or { session(1600000000, 5) }
        local before = dump(old); local ns = login({ [key or "Corin-"] = old })
        ok(ns.char ~= old, what); eq(ns.playerKey, "Player-1", what); eq(dump(old), before, what)
    end
    refused("another first name", { class = "PALADIN", level = 5 }, "John-")
    refused("another class", { class = "MAGE", level = 5 })
    refused("no class", { level = 5 })
    refused("a higher level", { class = "PALADIN", level = 61 })
    refused("a level gained since its last login", { class = "PALADIN", level = 60, sessions = { session(1600000000, 61) } })
    refused("no level", { class = "PALADIN", sessions = {} })
    refused("another surname", { class = "PALADIN", level = 5, name = "Corin", surname = "Lake" })
    refused("a damaged GUID", { class = "PALADIN", level = 5, guid = 7 })
end)

test("a record with a surname isn't taken over while the player's own surname is still loading", function()
    local other = { name = "Corin", surname = "Rivers", class = "PALADIN", level = 5, sessions = { session(1600000000, 5) } }
    local before = dump(other); local ns = login({ ["Corin-"] = other }, { playerGUID = "Player-2", surname = "" }, { noWorld = true })
    ok(ns.char ~= other); eq(ns.playerKey, "Player-2"); eq(dump(other), before)
    mock.surname = "Lake"; FireEvent("PLAYER_ENTERING_WORLD", true, false); eq(ns.char.surname, "Lake"); eq(dump(other), before)
    -- one without a surname still is
    local old = { class = "PALADIN", level = 5, sessions = {} }; eq(login({ ["Corin-"] = old }, { surname = "" }).char, old)
end)

test("of several old records that fit, only the one 0.20.0 would open is taken over", function()
    local function old() return { class = "PALADIN", level = 5, sessions = {} } end
    eq(login({ ["Corin-A"] = old(), ["Corin-B"] = old() }).playerKey, "Player-1")
    eq(login({ ["Corin-A"] = old(), ["Corin-"] = old(), ["Corin-B"] = old() }).playerKey, "Corin-")
end)

test("a hidden GUID never opens a record that has one, and is saved once it can be read", function()
    local other = { guid = "Player-7", class = "PALADIN", level = 10, sessions = {} }
    local ns = login({ ["Corin-"] = other }, { playerGUID = "" }, { noWorld = true })
    ok(ns.char ~= other); eq(ns.char.guid, nil); eq(ns.char.surname, "Rivers")
    mock.playerGUID = "Player-1"; FireEvent("PLAYER_ENTERING_WORLD", true, false); eq(ns.char.guid, "Player-1")
    local char = ns.char; ns = relog(60); eq(ns.char, char); eq(count(ns.db.characters), 2)
    -- not when another record is already this character's
    mock.playerGUID = mock.secret(); ns = relog(60, function() mock.playerGUID = "Player-1" end); ok(ns.char ~= char); eq(ns.char.guid, nil)
end)

test("damaged records don't stop a login", function()
    local ns = login({ ["Corin-"] = 5, ["Player-1"] = "x", [3] = { guid = "Player-1" }, ["Corin-A"] = { class = 5, level = "x", sessions = 3, current = 4 },
        ["Corin-B"] = { class = "PALADIN", level = 5, sessions = "x", current = 7 }, [""] = {} })
    eq(ns.playerKey, "Corin-B"); eq(#ns.char.sessions, 0); ok(ns.char.current)
end)

---------------------------------------------------------------------------
-- Joining a split character
---------------------------------------------------------------------------
local SPLIT = 1690000000 -- when the realm name went away
local REALM = "Corin-OldRealm7PvE"

-- The three records as they were found: 17 closed sessions and an open one, then 54 and an open one.
local function split()
    local old = { class = "PALADIN", level = 37, lastSeen = SPLIT, sessions = {}, factions = { [7] = true, [8] = true } }
    old.current = session(SPLIT - HOUR, 37, 1000); old.current.stop, old.current.endLevel = nil, 37
    for i = 1, 17 do old.sessions[i] = session(SPLIT - i * DAY, 37 - i, i) end
    local new = { class = "PALADIN", level = 60, guid = "Player-1", lastSeen = 1699999900, sessions = {}, factions = { [9] = true } }
    new.current = session(1699996000, 60, 5); new.current.stop = nil
    for i = 1, 54 do new.sessions[i] = session(SPLIT + 2400 + (54 - i) * 2 * HOUR, i == 54 and 37 or 50, 0) end
    return { ["Corin-"] = new, [REALM] = old, ["Dunn-"] = { class = "SHAMAN", level = 5, sessions = { session(SPLIT, 5) } } }, new, old
end

local function inOrder(char)
    for i = 2, #char.sessions do ok(char.sessions[i - 1].start > char.sessions[i].start, "out of order at " .. i) end
end

test("a character split by the realm change becomes one again, once", function()
    local characters, new, old = split(); local ns = login(characters)
    eq(ns.char, new); eq(ns.db.characters[REALM], nil); eq(count(ns.db.characters), 2)
    eq(#new.sessions, 72); ok(new.current); eq(new.current.stats.honor, 5); inOrder(new)
    local open = new.sessions[55]; eq(open.start, SPLIT - HOUR); eq(open.stop, SPLIT); eq(open.stats.honor, 1000)
    eq(new.sessions[56].stats.honor, 1); eq(new.sessions[72].stats.honor, 17)
    eq(new.factions[7], true); eq(new.factions[9], true); eq(new.guid, "Player-1"); eq(new.level, 60)
    eq(ns.Totals.ForCharacter(new, nil, nil, true).stats.honor, 1000 + 153 + 5); eq(new.archive, nil)
    ns.History:Toggle(); local list = ns.HistoryData.Characters(ns.db.characters)
    eq(#list, 2); eq(list[2].name, "Dunn"); eq(list[1].name, "Corin Rivers"); eq(list[1].info, "Level 60, 73 sessions")
    ns = relog(60); eq(#ns.char.sessions, 72); eq(count(ns.db.characters), 2)
end)

test("a split character is joined too when the session with the level in between was deleted", function()
    local characters, new, old = split(); table.remove(new.sessions) -- its first one, from level 37 to 38
    new.sessions[53].startLevel = 38; new.sessions[53].endLevel = 39
    local starts = {}
    for _, list in ipairs({ new.sessions, old.sessions, { old.current } }) do for _, s in ipairs(list) do starts[s.start] = 1 end end
    local ns = login(characters)
    eq(ns.char, new); eq(ns.db.characters[REALM], nil); eq(#new.sessions, 53 + 18); inOrder(new)
    for _, s in ipairs(new.sessions) do eq(starts[s.start], 1); starts[s.start] = nil end
    eq(next(starts), nil); eq(ns.Totals.ForCharacter(new, nil, nil, true).stats.honor, 1000 + 153 + 5)
    local before = dump(new.sessions); ns = relog(60); eq(dump(ns.char.sessions), before); eq(count(ns.db.characters), 2)
end)

test("the level cap comes from the client, and is 60 when that can't be read", function()
    local function joins(level, cap)
        local characters, new, old = split()
        new.sessions[54].startLevel, old.level, old.current.endLevel = level, level, level
        local ns = login(characters, nil, { noLogin = true })
        GetMaxPlayerLevel = cap; ns:InitCharacter()
        return ns.db.characters[REALM] == nil
    end
    eq(joins(37, function() return 37 end), false); eq(joins(60, function() return 70 end), true)
    for _, cap in ipairs({ function() return nil end, function() return 0 end, function() return mock.secret() end, false }) do
        eq(joins(60, cap or nil), false); eq(joins(59, cap or nil), true)
    end
end)

test("joining closes the old open session and its run where they were left", function()
    local characters, new, old = split()
    old.current.activeRun = 1
    old.current.runs = { { name = "Warsong Gulch", kind = "battleground", start = SPLIT - 900, played = 900, scored = true, stats = stats(9) } }
    login(characters)
    local s = new.sessions[55]; eq(s.activeRun, nil); eq(s.runs[1].stop, SPLIT); eq(s.runs[1].result, "left"); eq(s.stop, SPLIT)
    characters, new, old = split()
    old.current.runs = { { name = "Warsong Gulch", kind = "battleground", start = SPLIT - 900, stop = SPLIT - 100, played = 800, result = "split", openMatch = true, stats = stats(9) } }
    login(characters); eq(new.sessions[55].runs[1].openMatch, nil); eq(new.sessions[55].runs[1].result, "left")
end)

test("joining keeps to the cap: the oldest go to the archive, and nothing is lost or counted twice", function()
    local characters, new, old = split()
    for i = 1, 150 do table.insert(new.sessions, 54, session(SPLIT + 3 * HOUR + i, 50, 1)) end
    old.archive = { days = { ["2020-01-02"] = { sessions = 3, played = 60, active = 60, counts = { honor = 11 }, missing = {}, rep = {} } }, places = {} }
    local ns = login(characters)
    eq(#new.sessions, 200); eq(ns.db.characters[REALM], nil)
    local total = ns.Totals.ForCharacter(new, nil, nil, true)
    eq(total.sessions, 204 + 18 + 1 + 3); eq(total.stats.honor, 150 + 1153 + 5 + 11); eq(new.archive.days["2020-01-02"].counts.honor, 11)
end)

test("an archive of the old record comes along", function()
    local characters, new, old = split()
    old.archive = { days = { ["2020-01-02"] = { sessions = 3, played = 60, active = 60, counts = { honor = 11 }, missing = {}, rep = {} } },
        places = { x = { kind = "dungeon", name = "Deadmines", runs = 2 } } }
    login(characters); eq(new.archive.days["2020-01-02"].sessions, 3); eq(new.archive.places.x.runs, 2)
end)

test("nothing is joined unless it is certain", function()
    local function apart(what, change, who)
        local characters, new, old = split(); change(characters, new, old)
        local before, kept = dump(old), dump(new.sessions); local ns = login(characters, who)
        eq(dump(new.sessions), kept, what); eq(ns.db.characters[REALM], old, what); eq(#new.sessions + (new.current and 1 or 0) <= 56, true, what)
        for _, s in ipairs(type(old.sessions) == "table" and old.sessions or {}) do if type(s) == "table" then for _, x in ipairs(new.sessions) do ok(x.start ~= s.start, what) end end end
        eq(dump(old), before, what)
    end
    apart("another class", function(_, _, old) old.class = "MAGE" end)
    apart("no class", function(_, _, old) old.class = nil end)
    apart("a GUID of its own", function(_, _, old) old.guid, old.owner = "Player-8", "Player-8" end)
    apart("two levels gained in between", function(_, new) new.sessions[54].startLevel = 39 end)
    apart("a level lost in between", function(_, new) new.sessions[54].startLevel = 36 end)
    apart("no level", function(_, _, old) old.level, old.current.endLevel = nil, nil end)
    apart("a level gained in the old session", function(_, _, old) old.current.endLevel = 38 end)
    apart("both at level 1", function(_, new, old)
        new.sessions[54].startLevel, old.level, old.current.endLevel = 1, 1, 1
    end)
    for _, last in ipairs({ 60, 59 }) do
        apart("the level cap after " .. last, function(_, new, old)
            new.sessions[54].startLevel, old.level, old.current.endLevel = 60, last, last
        end)
    end
    apart("no level at the start of the first session", function(_, new) new.sessions[54].startLevel = nil end)
    apart("seen after the first session began", function(_, _, old) old.lastSeen = SPLIT + 2400 end)
    apart("never seen", function(_, _, old) old.lastSeen = nil end)
    apart("a session that ends later", function(_, _, old) old.sessions[3].stop = SPLIT + 2 * DAY end)
    apart("two old records", function(c) c["Corin-Other"] = { class = "PALADIN", level = 5, sessions = {} } end)
    apart("another old record of unknown class", function(c) c["Corin-Other"] = { level = 5, sessions = {} } end)
    apart("a damaged session", function(_, _, old) old.sessions[4] = 7 end)
    apart("a hole in the list", function(_, _, old) old.sessions[4] = nil end)
    apart("a session without a start", function(_, _, old) old.sessions[4].start = "soon" end)
    apart("a damaged session in the current record", function(_, new) new.sessions[4].start = nil end)
    apart("a damaged session list", function(_, _, old) old.sessions = 5 end)
    apart("a damaged open session", function(_, _, old) old.current = 5 end)
    apart("older sessions already in the archive", function(_, new)
        new.archive = { days = { ["2023-08-01"] = { sessions = 1, played = 60, active = 60, counts = {}, missing = {}, rep = {} } }, places = {} } end)
    apart("the current record has a realm too", function(c, new) c["Corin-"], c["Corin-Here"] = nil, new end)
    apart("another first name", function(c, new) c["Corin-"], c["Jack-"] = nil, new end)
    apart("someone else logs in", function() end, { playerName = "Dunn", surname = "Hill", class = "SHAMAN", level = 5, playerGUID = "Player-3" })
end)

test("an error while joining leaves both records as they were", function()
    local characters, new, old = split(); local ns = login(characters, nil, { noLogin = true }); local before = dump(old)
    ns.Totals.Trim = function() error("no") end; ns:InitCharacter()
    eq(ns.db.characters[REALM], old); eq(dump(old), before); eq(#new.sessions, 54)
end)

test("another character with the same first name doesn't take over the first part of a split one", function()
    local characters, new, old = split(); local ns = login(characters, { playerGUID = "Player-2", surname = "Lake" })
    eq(ns.playerKey, "Player-2"); eq(ns.db.characters[REALM], old); eq(old.guid, nil)
    mock.playerGUID, mock.surname = "Player-1", "Rivers"; ns = relog(60)
    eq(ns.char, new); eq(ns.db.characters[REALM], nil); eq(#new.sessions, 72)
end)

test("nor one that can't be joined for certain", function()
    for _, change in ipairs({ function(_, old) old.level, old.current.endLevel = 35, 35 end,
        function(new) new.archive = { days = { ["2023-08-01"] = { sessions = 1, played = 60, active = 60, counts = {}, missing = {}, rep = {} } }, places = {} } end }) do
        local characters, new, old = split(); change(new, old)
        local ns = login(characters, { playerGUID = "Player-2", surname = "Lake" }); eq(ns.playerKey, "Player-2"); eq(old.guid, nil)
    end
    -- the record without a realm is of another class, so the old one isn't its first part
    local characters, new, old = split(); new.class = "MAGE"
    eq(login(characters, { playerGUID = "Player-2", surname = "Lake" }).char, old)
end)

test("two halves with the same GUID are joined too", function()
    local characters, new, old = split(); old.guid = "Player-1"; local ns = login(characters)
    eq(ns.char, new); eq(#new.sessions, 72); eq(ns.db.characters[REALM], nil)
end)

test("a character whose GUID was never saved gets its record and its first part in one login", function()
    local characters, new = split(); new.guid = nil; login(characters)
    eq(new.guid, "Player-1"); eq(#new.sessions, 72); eq(TacoSeshDB.characters[REALM], nil)
end)

---------------------------------------------------------------------------
-- On screen
---------------------------------------------------------------------------
-- Two characters with the same full name and long ones at that, with all characters on display.
local function twins(name, surname)
    local ns = login({ alt = { guid = "Player-5", name = name, surname = surname, class = "MAGE", level = 30, lastSeen = 1600000000,
        sessions = { session(1699900000, 30, 300), session(1699800000, 30, 100) } } }, { playerName = name, surname = surname })
    ns.char.sessions[1] = session(1699850000, 60, 50); ns.char.sessions[2] = session(1699750000, 60, 50)
    local H = ns.History; H:Toggle(); H:SetCharacter("*"); H:SetTab("honor")
    return ns, H, TacoSeshDB.characters.alt
end

local function pick(H, record) H:SelectEntry(H:View().byRecord[record]) end

test("with all characters, everything names the right one of two with the same name", function()
    local ns, H, alt = twins("Ann", "Oak"); local popup
    StaticPopup_Show = function(which, _, _, data) popup = { info = StaticPopupDialogs[which], data = data } end
    pick(H, alt.sessions[1])
    local step = H.bar.steps.session
    eq(text(step.label):sub(1, 8), "Ann Oak "); has(text(step.label), "Ann Oak (Mage) ")
    has(text(H.record.first), "Ann Oak (Mage), "); has(text(H.record.lines[1]), "Ann Oak (Mage)'s usual")
    for _, bar in ipairs(H.chart.bars) do if bar:IsVisible() then has(hover(bar), bar.entry.char == "alt" and "Ann Oak (Mage)" or "Ann Oak (Paladin)") end end
    local gone, kept = alt.sessions[1], alt.sessions[2]
    H.deleteButton:Click(); has(popup.info.text, "Delete Ann Oak (Mage)'s session of "); popup.info.OnAccept(nil, popup.data)
    eq(#alt.sessions, 1); eq(alt.sessions[1], kept); ok(gone ~= kept); eq(#ns.char.sessions, 2)
    StaticPopup_Show = nil
end)

test("the character menu shows full names, and the class only where two share one", function()
    local ns, H = twins("Ann", "Oak"); TacoSeshDB.characters["Bea-SomeRealm"] = { class = "HUNTER", level = 9, sessions = {} }
    local items = {}
    MenuUtil = { CreateContextMenu = function(_, build) build(nil, { CreateButton = function(_, t) items[#items + 1] = plain(t) end }) end }
    H.bar.character:Click(); MenuUtil = nil
    eq(table.concat(items, "|"), "All characters|Ann Oak (Paladin)  Level 60, 3 sessions|Ann Oak (Mage)  Level 30, 2 sessions|Bea  Level 9, no sessions")
end)

test("long names stay inside their boxes in every theme, with the rest on hover", function()
    local ns, H, alt = twins(LONG, LONGER); local full = LONG .. " " .. LONGER; local checked = 0
    local s = alt.sessions[1]
    local run = { name = "The Extraordinarily Long Winded Catacombs of Testing", kind = "dungeon", start = s.start, stop = s.stop, played = 1800, away = 0, stats = stats(40) }
    -- A text wider than its box is whole on hover.
    local function whole(fs, frame, what) if fs:GetStringWidth() > fs._width then has(hover(frame), text(fs)) end; ok(fs._width > 0, what) end
    local function inLine(step, theme)
        local h, fits = hover(step), step.label:GetStringWidth() <= step.label._width
        ok(fits or h:find(text(step.label), 1, true) or h:find(full .. " (Mage) ", 1, true), theme .. ": a step's text: " .. text(step.label) .. " | " .. h)
        ok(step._points[1][2] + step._width <= 780 - 132, theme .. ": the step ends before Older")
    end
    local function tabs(theme)
        for tab, b in pairs(H.tabs) do ok(b.value:GetStringWidth() <= b.value._width, theme .. ": the " .. tab .. " tab") end
    end
    for _, theme in ipairs(ns.Theme:List()) do
        local key = theme.key
        ns.Theme:SetTheme(key)
        H:SetCharacter("*"); tabs(key); inLine(H.bar.steps.range, key); whole(H.record.first, H.record.host, key); whole(H.record.title, H.record.host, key)
        pick(H, s)
        local step = H.bar.steps.session; local label = step.label
        ok(label:GetStringWidth() <= label._width, key .. ": the step's text")
        -- With room for the name but not the class after it, it is whole without the class, which hovering adds.
        local bare = text(label):find(full .. " yesterday ", 1, true) and hover(step):find(full .. " (Mage) ", 1, true)
        ok(bare or text(label):find("... ", 1, true) or text(label):find(full .. " (Mage) ", 1, true), key .. ": the name, shortened or whole: " .. text(label))
        has(text(label), ", 1h"); inLine(step, key); tabs(key)
        ok(H.record.first:GetStringWidth() <= H.record.first._width, key .. ": the first line"); eq(H.record.first._width, 224)
        has(text(H.record.first), date("%H:%M", s.start)); has(hover(H.record.host), full .. " (Mage), ")
        whole(H.record.title, H.record.host, key)
        -- With a long run: it titles the session and has a card and a step of its own.
        s.runs[1] = run; H:Refresh(); inLine(step, key); whole(H.record.title, H.record.host, key); tabs(key)
        local cards = 0
        for _, row in ipairs(H.runs.rows) do
            if row:IsVisible() and row.item.entry then
                cards = cards + 1
                ok(row.label._points[1][2] + row.label._width <= row.value._points[1][2], key .. ": the card's name")
                has(hover(row), s.runs[1].name)
            end
        end
        eq(cards, 1, key)
        pick(H, s.runs[1]); inLine(H.bar.steps.run, key); inLine(H.bar.steps.session, key); whole(H.record.title, H.record.host, key); has(hover(H.record.host), full .. " (Mage), ")
        s.runs[1] = nil; H:SetCharacter("alt")
        local b = H.bar.character; ok(b._width <= 194, key .. ": the button's width"); has(hover(b), full .. " (Mage)  Level 30")
        ok(b._points[1][2] + b._width < H.bar.range._points[1][2], key .. ": left of the days")
        checked = checked + 1
    end
    ok(checked > 5)
end)

test("a name that only just doesn't fit drops the level, and a short one keeps it", function()
    local ns, H = twins("Ann", "Oak"); H:SetCharacter(ns.playerKey); has(text(H.bar.character.label), "Level 60"); eq(H.bar.character.full, nil)
    ns, H = twins("Bartholomew", "Oakes"); H:SetCharacter(ns.playerKey)
    eq(text(H.bar.character.label), "Bartholomew Oakes (Paladin)"); has(hover(H.bar.character), "Bartholomew Oakes (Paladin)  Level 60")
end)

test("names with accents are shortened between letters", function()
    local ns = login(); local fs = UIParent:CreateFontString()
    ns.Widgets.FitName(fs, function(n) return n end, ("é"):rep(40), ("é"):rep(40), 100)
    local cut = fs:GetText():gsub("%.%.%.$", ""); eq(cut, ("é"):rep(#cut / 2)); ok(#cut < 80)
end)
