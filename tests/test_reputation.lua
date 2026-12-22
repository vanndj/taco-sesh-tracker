local function withFactions(m)
    m.factions = {
        [529] = { name = "Argent Dawn", standing = 4000, reaction = 5, low = 3000, high = 9000 },
        [21] = { name = "Booty Bay", standing = 500 },
        [87] = { name = "Bloodsail Buccaneers", standing = -6500, reaction = 1 },
    }
    m.factionRows = { 529 }
end
local function rep(ns, id) local e = ns.Session:Current().stats.rep[id]; return e and e.net or 0 end
local function change(id, delta)
    mock.factions[id].standing = mock.factions[id].standing + delta
    FireEvent("FACTION_STANDING_CHANGED", id, 4)
    FireEvent("UPDATE_FACTION")
end
local function say(text) FireEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", text) end

test("a gain counts once though two events and a chat line report it", function()
    local ns = boot(withFactions); ns.Session:StartRun("Farm", "manual")
    say("Reputation with Argent Dawn increased by 25."); change(529, 25)
    eq(rep(ns, 529), 25); eq(ns.Session:ActiveRun().stats.rep[529].name, "Argent Dawn")
    eq(ns.Session:ActiveRun().stats.rep[529].net, 25)
end)

test("several factions and losses are kept apart", function()
    local ns = boot(withFactions)
    change(21, -125); change(87, 25); change(529, 10); change(529, 10)
    eq(rep(ns, 21), -125); eq(rep(ns, 87), 25); eq(rep(ns, 529), 20)
end)

test("a faction under a collapsed header is tracked by ID", function()
    local ns = boot(withFactions); change(21, 5) -- not in the visible list
    eq(rep(ns, 21), 5)
end)

test("UPDATE_FACTION alone is enough", function()
    local ns = boot(withFactions); mock.factions[21].standing = 530; FireEvent("UPDATE_FACTION")
    eq(rep(ns, 21), 30)
end)

test("a gain that changes the standing is still one number", function()
    local ns = boot(withFactions)
    mock.factions[529] = { name = "Argent Dawn", standing = 9100, reaction = 6, low = 9000, high = 21000 }
    FireEvent("FACTION_STANDING_CHANGED", 529, 6); eq(rep(ns, 529), 5100)
end)

test("standing from before login, a reload or a re-log never counts", function()
    local ns = boot(withFactions); FireEvent("UPDATE_FACTION"); eq(rep(ns, 529), 0)
    change(529, 40)
    ns = relog(0); FireEvent("PLAYER_ENTERING_WORLD", false, true); FireEvent("UPDATE_FACTION"); eq(rep(ns, 529), 40)
    mock.factions[529].standing = 8000
    ns = relog(600); FireEvent("PLAYER_ENTERING_WORLD", true, false); FireEvent("UPDATE_FACTION"); eq(rep(ns, 529), 40)
    change(529, 1); eq(rep(ns, 529), 41)
end)

test("a faction met for the first time takes its amount from the chat line, in either order", function()
    local ns = boot(withFactions)
    mock.factions[9001] = { name = "New Friends", standing = 75 }
    FireEvent("FACTION_STANDING_CHANGED", 9001, 4); FireEvent("UPDATE_FACTION")
    say("Reputation with New Friends increased by 75."); Tick(1.5); eq(rep(ns, 9001), 75)
    mock.factions[9002] = { name = "New Foes", standing = -40 }
    say("Reputation with New Foes decreased by 40."); FireEvent("FACTION_STANDING_CHANGED", 9002, 4)
    Tick(1.5); eq(rep(ns, 9002), -40)
    change(9001, 10); eq(rep(ns, 9001), 85)
end)

test("the chat line of a first meeting may carry a bonus note", function()
    local ns = boot(withFactions)
    mock.factions[9001] = { name = "New Friends", standing = 55 }
    say("Reputation with New Friends increased by 55. (+5.0 Rested bonus)"); FireEvent("FACTION_STANDING_CHANGED", 9001, 4)
    Tick(1.5); eq(rep(ns, 9001), 55)
end)

test("a first meeting with no chat line is only a baseline", function()
    local ns = boot(withFactions)
    mock.factions[9001] = { name = "New Friends", standing = 75 }
    FireEvent("FACTION_STANDING_CHANGED", 9001, 4); Tick(2)
    say("Reputation with New Friends increased by 75."); eq(rep(ns, 9001), 0)
    change(9001, 5); eq(rep(ns, 9001), 5)
end)

test("a faction that shows up just before its first gain counts it once, in any order", function()
    local text = "Reputation with New Friends increased by 75."
    local function gain() mock.factions[9001].standing = 75; FireEvent("FACTION_STANDING_CHANGED", 9001, 4) end
    for _, steps in ipairs({ { gain, function() say(text) end }, { function() say(text) end, gain }, { gain } }) do
        local ns = boot(withFactions)
        mock.factions[9001] = { name = "New Friends", standing = 0 }; mock.factionRows = { 529, 9001 }
        FireEvent("UPDATE_FACTION")
        for _, step in ipairs(steps) do step() end
        Tick(1.5); eq(rep(ns, 9001), 75)
        change(9001, 5); eq(rep(ns, 9001), 80)
    end
end)

test("logging out during a first meeting keeps the gain, in the run too", function()
    local ns = boot(withFactions); ns.Session:StartRun("Farm", "manual")
    mock.factions[9001] = { name = "New Friends", standing = 75 }
    FireEvent("FACTION_STANDING_CHANGED", 9001, 4); say("Reputation with New Friends increased by 75.")
    ns = relog(0); Tick(1.5)
    eq(rep(ns, 9001), 75); eq(ns.Session:ActiveRun().stats.rep[9001].net, 75)
end)

test("logging out in a dungeon during a first meeting keeps the gain in the run", function()
    local ns = boot(withFactions)
    mock.inInstance, mock.instanceType, mock.instanceName = true, "party", "The Deadmines"; FireEvent("PLAYER_ENTERING_WORLD", false, false)
    mock.factions[9001] = { name = "New Friends", standing = 75 }
    FireEvent("FACTION_STANDING_CHANGED", 9001, 4); say("Reputation with New Friends increased by 75.")
    mock.inInstance, mock.instanceType = false, "none"
    ns = relog(11 * 60); eq(ns.Session:Current().runs[1].stats.rep[9001].net, 75)
end)

test("a standing that turns unreadable during a first meeting is not counted again later", function()
    local ns = boot(withFactions)
    mock.factions[9001] = { name = "New Friends", standing = 0 }; mock.factionRows = { 9001 }; FireEvent("UPDATE_FACTION")
    say("Reputation with New Friends increased by 75."); mock.factions[9001].standing = 75; mock.secrets = { [75] = true }
    Tick(1.5); mock.secrets = {}; FireEvent("UPDATE_FACTION"); eq(rep(ns, 9001), 75)
end)

test("standings that load between login and the world are a baseline, not a gain", function()
    local ns = boot(withFactions, { noWorld = true })
    mock.factions[529].standing = 8000; FireEvent("UPDATE_FACTION"); FireEvent("PLAYER_ENTERING_WORLD", true, false)
    FireEvent("UPDATE_FACTION"); eq(rep(ns, 529), 0); change(529, 5); eq(rep(ns, 529), 5)
end)

test("a secret chat line is never read", function()
    local ns = boot(withFactions)
    local text = "Reputation with New Friends increased by 75."
    mock.secrets = { [text] = true }; mock.factions[9001] = { name = "New Friends", standing = 75 }
    say(text); FireEvent("FACTION_STANDING_CHANGED", 9001, 4); Tick(1.5); eq(rep(ns, 9001), 0)
end)

test("a faction seen once is remembered for the next login", function()
    local ns = boot(withFactions)
    mock.factions[9001] = { name = "New Friends", standing = 75 }
    FireEvent("FACTION_STANDING_CHANGED", 9001, 4); Tick(1.5)
    ns = relog(60); change(9001, 5); eq(rep(ns, 9001), 5)
end)

test("damaged remembered factions are dropped", function()
    local ns = boot(function(m)
        withFactions(m)
        TacoSeshDB = { version = 1, characters = { ["Vann-Stormrage"] = { class = "MAGE", level = 20, sessions = {}, factions = "x" } } }
    end)
    eq(type(ns.char.factions), "table"); change(529, 5); eq(rep(ns, 529), 5)
    ns.char.factions.junk = true; ns = relog(0); change(529, 5); eq(rep(ns, 529), 10)
end)

test("rank points, plain headers and other major factions are not reputation", function()
    local ns = boot(function(m)
        withFactions(m); m.majorFactions[2802] = true
        m.factions[2800] = { name = "PvP Rank Points", standing = 10 }
        m.factions[2802] = { name = "Legacy Track", standing = 10 }
        m.factions[469] = { name = "Alliance", standing = 10, isHeader = true }
        m.factions[169] = { name = "Steamwheedle Cartel", standing = 10, isHeader = true, isHeaderWithRep = true }
        m.factionRows = { 469, 169, 2800, 2802, 529 }
    end)
    change(2800, 5); change(2802, 5); change(469, 5); change(169, 5)
    eq(rep(ns, 2800), 0); eq(rep(ns, 2802), 0); eq(rep(ns, 469), 0); eq(rep(ns, 169), 5)
end)

test("secret standings and IDs are skipped without losing the baseline", function()
    local ns = boot(withFactions)
    mock.secrets = { [4010] = true, [31337] = true }
    FireEvent("FACTION_STANDING_CHANGED", 31337, 4)
    change(529, 10); eq(rep(ns, 529), 0)
    change(529, 10); eq(rep(ns, 529), 20)
end)

test("progress describes the current standing", function()
    local ns = boot(withFactions)
    local reaction, label, into, size, nextLabel = ns.Reputation:Progress(529)
    eq(reaction, 5); eq(label, "Friendly"); eq(into, 1000); eq(size, 6000); eq(nextLabel, "Honored")
    mock.factions[529] = { name = "Argent Dawn", standing = 42500, reaction = 8, low = 42000, high = 42999 }
    reaction, label, into, size, nextLabel = ns.Reputation:Progress(529)
    eq(reaction, 8); eq(label, "Exalted"); eq(nextLabel, nil)
    eq(ns.Reputation:Progress(12345), nil)
    mock.secrets = { [42500] = true }; eq(ns.Reputation:Progress(529), nil)
end)

test("a client without the reputation API or events loads fine", function()
    local ns = boot(function(m)
        C_Reputation = nil
        m.missingEvents = { FACTION_STANDING_CHANGED = true, CHAT_MSG_COMBAT_FACTION_CHANGE = true, UPDATE_FACTION = true }
    end)
    ok(ns.ready); eq(ns.Reputation:Progress(529), nil)
end)
