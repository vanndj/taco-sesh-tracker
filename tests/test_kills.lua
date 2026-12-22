-- Kills come from the PARTY_KILL frame event (attackerGUID, targetGUID), added in 12.0 when
-- the combat log events became forbidden to addons.
local function partyKill(attacker, target) FireEvent("PARTY_KILL", attacker, target) end

local function counter(ns)
    local hits = { n = 0 }
    ns:On("KILL", function(guid) hits.n = hits.n + 1; hits.last = guid end)
    return hits
end

test("never registers a forbidden combat log event", function()
    boot()
    eq(#mock.forbidden, 0, "forbidden registrations: " .. table.concat(mock.forbidden, ","))
end)

test("party kill by the player counts", function()
    local ns = boot(); local hits = counter(ns)
    partyKill("Player-1", "Creature-A")
    eq(hits.n, 1); eq(hits.last, "Creature-A")
end)

test("party kill by a group member counts, a stranger does not", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } }; m.guids = { party1 = "Player-2" } end)
    local hits = counter(ns)
    partyKill("Player-2", "Creature-A")
    partyKill("Player-9", "Creature-B")
    eq(hits.n, 1)
end)

test("raid members count when in a raid", function()
    local ns = boot(function(m)
        m.raid = true; m.group = { { name = "Bob" } }; m.guids = { raid7 = "Player-7" }
    end)
    local hits = counter(ns)
    partyKill("Player-7", "Creature-R")
    eq(hits.n, 1)
end)

test("a kill by the player's pet counts", function()
    local ns = boot(function(m) m.petGUID = "Pet-7" end); local hits = counter(ns)
    partyKill("Pet-7", "Creature-P")
    eq(hits.n, 1)
end)

test("a kill by a party member's pet counts", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } }; m.guids = { partypet1 = "Pet-8" } end)
    local hits = counter(ns)
    partyKill("Pet-8", "Creature-Q")
    eq(hits.n, 1)
end)

test("a pet summoned after login is picked up", function()
    local ns = boot(); local hits = counter(ns)
    partyKill("Pet-9", "Creature-S") -- no pet yet: not ours
    mock.petGUID = "Pet-9"; FireEvent("UNIT_PET", "player")
    partyKill("Pet-9", "Creature-T")
    eq(hits.n, 1)
end)

test("the same target is not counted twice", function()
    local ns = boot(); local hits = counter(ns)
    partyKill("Player-1", "Creature-C")
    partyKill("Player-1", "Creature-C")
    eq(hits.n, 1)
end)

test("killing a group member is not a kill", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } }; m.guids = { party1 = "Player-2" } end)
    local hits = counter(ns)
    partyKill("Player-1", "Player-2")
    eq(hits.n, 0)
end)

test("kills before login are ignored", function()
    local ns = boot(nil, { noLogin = true }); local hits = counter(ns)
    partyKill("Player-1", "Creature-E")
    eq(hits.n, 0)
end)

test("a secret target GUID still counts, without passing the secret on", function()
    local ns = boot(function(m) m.secrets = { ["Secret-1"] = true } end); local hits = counter(ns)
    partyKill("Player-1", "Secret-1")
    eq(hits.n, 1); eq(hits.last, nil)
end)

-- In instances the client hides both GUIDs, whoever landed the blow.
test("a kill with hidden GUIDs counts in dungeons and raids", function()
    local ns = boot(function(m) m.secrets = { ["Secret-1"] = true, ["Secret-2"] = true } end); local hits = counter(ns)
    for _, kind in ipairs({ "party", "raid" }) do
        mock.inInstance, mock.instanceType, mock.instanceName = true, kind, "Uldaman"
        partyKill("Secret-1", "Secret-2")
    end
    eq(hits.n, 2); eq(hits.last, nil)
end)

test("a dungeon kill with only the attacker hidden still counts once", function()
    local ns = boot(function(m) m.secrets = { ["Secret-1"] = true } end); local hits = counter(ns)
    mock.inInstance, mock.instanceType = true, "party"
    partyKill("Secret-1", "Creature-D"); partyKill("Secret-1", "Creature-D"); partyKill("Secret-1", "Player-1")
    eq(hits.n, 1); eq(hits.last, "Creature-D")
end)

test("hidden kills in a battleground are not counted: anyone may have died to anyone", function()
    local ns = boot(function(m) m.secrets = { ["Secret-1"] = true, ["Secret-2"] = true } end); local hits = counter(ns)
    mock.inInstance, mock.instanceType = true, "pvp"
    partyKill("Secret-1", "Secret-2"); partyKill("Player-1", "Secret-2")
    eq(hits.n, 0)
end)

test("killing an enemy player is a killing blow, not a mob kill", function()
    local ns = boot(); local hits = counter(ns)
    partyKill("Player-1", "Player-66")
    eq(hits.n, 0)
end)

test("a secret attacker GUID in the open world is never ours", function()
    local ns = boot(function(m) m.secrets = { ["Secret-2"] = true } end); local hits = counter(ns)
    partyKill("Secret-2", "Creature-F")
    eq(hits.n, 0)
end)

test("a client without PARTY_KILL loads fine and counts nothing", function()
    local ns = boot(function(m) m.missingEvents = { PARTY_KILL = true } end); local hits = counter(ns)
    partyKill("Player-1", "Creature-G")
    eq(hits.n, 0); ok(ns.ready, "addon should still be ready")
end)
