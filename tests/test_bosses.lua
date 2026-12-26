-- Zul'Farrak: 8 bosses and 3 rares without an encounter.
local ANTUSUL, THEKA, UKORZ = 595, 596, 600
local MAP = { ["Zul'Farrak"] = 209, ["Scarlet Monastery"] = 189, ["Dire Maul"] = 429, ["Stratholme"] = 329,
    ["Ruins of Lordaeron"] = 2999, ["Mystery Hole"] = 9999, ["Sunken Temple"] = 109,
    ["Blackrock Spire"] = 229 }

local function enter(name, kind)
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, kind or "party", name, MAP[name]
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function ended(id, name, success) FireEvent("ENCOUNTER_END", id, name or "Boss", 1, 5, success or 1, {}) end
local function kill(id, name) ended(id, name); FireEvent("BOSS_KILL", id, name or "Boss") end
local function creature(npc) return "Creature-0-4170-209-18-" .. npc .. "-00005A1B2C" end

local function list(ns) return ns.Bosses:List(ns.Session:ActiveRun()) end
local function row(ns, name)
    for _, group in ipairs((list(ns) or { groups = {} }).groups) do
        for _, r in ipairs(group.rows) do if r.name == name then return r end end
    end
end
local function count(ns)
    local l = list(ns)
    return l and (l.killed .. "/" .. tostring(l.total))
end
local function inside(name, kind)
    local ns = boot()
    enter(name or "Zul'Farrak", kind)
    return ns
end

-- Kills
test("a dungeon lists its bosses in order, alive, with the rares last", function()
    local ns = inside()
    local l = list(ns)
    eq(count(ns), "0/8"); eq(#l.groups, 1); eq(l.groups[1].heading, nil)
    local rows = l.groups[1].rows
    eq(#rows, 11); eq(rows[1].name, "Antu'sul"); eq(rows[1].killed, false)
    for i, r in ipairs(rows) do eq(r.rare, i > 8, r.name) end
end)

test("a kill counts once when both events fire, with the time into the run", function()
    local ns = inside()
    Tick(375); kill(ANTUSUL, "Antu'sul")
    eq(count(ns), "1/8"); eq(row(ns, "Antu'sul").killed, true); eq(row(ns, "Antu'sul").at, 375)
    Tick(5); FireEvent("BOSS_KILL", ANTUSUL, "Antu'sul")
    eq(count(ns), "1/8"); eq(row(ns, "Antu'sul").at, 375)
end)

test("time away counts in the time into the run", function()
    local ns = inside()
    Tick(60); mock.away = true; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(240); mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(75); kill(ANTUSUL, "Antu'sul")
    eq(row(ns, "Antu'sul").at, 375); eq(ns.Session:ActiveRun().away, 240)
end)

test("BOSS_KILL alone is enough", function()
    local ns = inside()
    FireEvent("BOSS_KILL", THEKA, "Theka the Martyr")
    eq(count(ns), "1/8")
end)

test("a wipe doesn't count", function()
    local ns = inside()
    ended(ANTUSUL, "Antu'sul", 0)
    eq(count(ns), "0/8")
end)

test("an encounter that isn't in the list is added once it's killed, outside the total", function()
    local ns = inside()
    Tick(60); kill(4242, "Surprise Guest")
    eq(count(ns), "0/8")
    local r = row(ns, "Surprise Guest")
    eq(r.killed, true); eq(r.at, 60); eq(r.rare, false)
    eq(list(ns).groups[1].rows[9].name, "Surprise Guest") -- before the rares
end)

test("an encounter without a known ID is matched by its name", function()
    local ns = inside()
    ns.BossData[209].bosses[1].encounter = nil
    kill(4242, "Antu'sul")
    eq(count(ns), "1/8"); eq(#list(ns).groups[1].rows, 11)
end)

test("one of two dragons that fight together is enough", function()
    local ns = inside("Sunken Temple")
    kill(4242, "Early Guest"); kill(3585, "Hazzas"); Tick(90); kill(3586, "Morphaz")
    eq(row(ns, "Morphaz and Hazzas").killed, true); eq(list(ns).killed, 1)
    eq(row(ns, "Early Guest").killed, true); eq(row(ns, "Morphaz and Hazzas").at, 0)
end)

test("an unknown instance shows nothing until something dies there", function()
    local ns = inside("Mystery Hole")
    eq(list(ns), nil)
    kill(4242, "Surprise Guest")
    eq(count(ns), "1/nil"); eq(list(ns).groups[1].rows[1].name, "Surprise Guest")
end)

test("a kill tells the rest of the addon", function()
    local ns = inside()
    local fired = 0
    ns:On("BOSS_CHANGED", function() fired = fired + 1 end)
    kill(ANTUSUL); eq(fired, 1)
end)

-- Rares
test("a rare's XP message marks it, outside the total", function()
    local ns = inside()
    Tick(120)
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Dustwraith dies, you gain 310 experience. (+44 group bonus)")
    eq(row(ns, "Dustwraith").killed, true); eq(row(ns, "Dustwraith").at, 120); eq(count(ns), "0/8")
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Zerillis dies, you gain 300 experience. (12 exp Rested bonus)")
    eq(row(ns, "Zerillis").killed, true)
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "You gain 20 experience.")
    eq(row(ns, "Sandarr Dunereaver").killed, false)
end)

test("XP from something with a similar name or from a boss with an encounter doesn't count", function()
    local ns = inside()
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Dustwraith Jr dies, you gain 310 experience.")
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Antu'sul dies, you gain 310 experience.")
    eq(row(ns, "Dustwraith").killed, false); eq(count(ns), "0/8")
end)

test("a dead rare seen as target or mouseover is marked", function()
    local ns = inside()
    mock.guids.target = creature(10081)
    FireEvent("PLAYER_TARGET_CHANGED"); eq(row(ns, "Dustwraith").killed, false)
    mock.dead.target = true
    FireEvent("PLAYER_TARGET_CHANGED"); eq(row(ns, "Dustwraith").killed, true)
    mock.guids.mouseover, mock.dead.mouseover = creature(10082), true
    FireEvent("UPDATE_MOUSEOVER_UNIT"); eq(row(ns, "Zerillis").killed, true)
end)

test("a rare that dies while it is the target is marked", function()
    local ns = inside()
    mock.guids.target = creature(10081)
    FireEvent("PLAYER_TARGET_CHANGED")
    mock.secrets["guid?"] = true
    FireEvent("PARTY_KILL", "guid?", "guid?")
    mock.dead.target = true -- the unit can still be alive when the event fires
    Tick(1)
    eq(row(ns, "Dustwraith").killed, true)
end)

test("a dead target with a hidden GUID is matched by its name", function()
    local ns = inside()
    mock.guids.target, mock.dead.target, mock.names.target = "hidden", true, "Dustwraith"
    mock.secrets.hidden = true
    FireEvent("PLAYER_TARGET_CHANGED")
    eq(row(ns, "Dustwraith").killed, true)
end)

test("looting a rare marks it", function()
    local ns = inside()
    mock.lootSources = { creature(7789), creature(10080) }
    FireEvent("LOOT_OPENED")
    eq(row(ns, "Sandarr Dunereaver").killed, true); eq(row(ns, "Zerillis").killed, false)
end)

test("picking a living rare's pocket doesn't mark it", function()
    local ns = inside()
    mock.guids.target, mock.lootSources = creature(10081), { creature(10081) }
    FireEvent("LOOT_READY"); FireEvent("LOOT_OPENED")
    eq(row(ns, "Dustwraith").killed, false)
    mock.dead.target = mock.secret() -- can't tell
    FireEvent("LOOT_READY"); eq(row(ns, "Dustwraith").killed, false)
    mock.dead.target = true
    FireEvent("LOOT_READY"); eq(row(ns, "Dustwraith").killed, true)
end)

test("a dead player or pet with a rare's name doesn't mark it", function()
    local ns = inside()
    mock.names.target, mock.dead.target = "Dustwraith", true
    for _, guid in ipairs({ "Player-4170-00005A1B", "Pet-0-4170-209-18-10081-00005A1B2C" }) do
        mock.guids.target = guid
        FireEvent("PLAYER_TARGET_CHANGED"); eq(row(ns, "Dustwraith").killed, false, guid)
    end
    mock.guids.target, mock.players.target = mock.secret(), true
    FireEvent("PLAYER_TARGET_CHANGED"); eq(row(ns, "Dustwraith").killed, false)
end)

test("a chest with a rare's number isn't that rare", function()
    local ns = inside()
    mock.lootSources = { "GameObject-0-4170-209-18-10081-00005A1B2C" }
    FireEvent("LOOT_OPENED"); eq(row(ns, "Dustwraith").killed, false)
end)

test("a rare that dies right after something else is still checked", function()
    local ns = inside()
    mock.guids.target = creature(7789)
    FireEvent("PARTY_KILL", "Player-1", creature(7789)); Tick(0.4)
    mock.guids.target = creature(10081)
    FireEvent("PARTY_KILL", "Player-1", creature(10081)); Tick(0.2)
    mock.dead.target = true
    Tick(1); eq(row(ns, "Dustwraith").killed, true)
end)

test("a rare's body seen again much later doesn't start the list over", function()
    local ns = inside()
    kill(ANTUSUL)
    mock.guids.target, mock.dead.target = creature(10081), true
    FireEvent("PLAYER_TARGET_CHANGED"); Tick(600); FireEvent("PLAYER_TARGET_CHANGED")
    eq(count(ns), "1/8"); eq(row(ns, "Dustwraith").at, 0)
end)

test("secret values are never used", function()
    local ns = inside()
    local S = { id = 595, name = "Antu'sul", text = "Dustwraith dies, you gain 310 experience.",
        reset = "Zul'Farrak has been reset.", guid = creature(10081), rare = "Zerillis" }
    kill(THEKA, "Theka the Martyr")
    for _, v in pairs(S) do mock.secrets[v] = true end
    kill(S.id, S.name); ended(4242, S.name)
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", S.text)
    FireEvent("CHAT_MSG_SYSTEM", S.reset)
    mock.guids.target, mock.names.target, mock.dead.target = S.guid, S.rare, true
    mock.guids.mouseover, mock.names.mouseover, mock.dead.mouseover = S.guid, S.rare, true
    mock.lootSources = { S.guid }
    FireEvent("PLAYER_TARGET_CHANGED"); FireEvent("UPDATE_MOUSEOVER_UNIT"); FireEvent("LOOT_OPENED")
    eq(count(ns), "1/8"); eq(row(ns, "Dustwraith").killed, false); eq(row(ns, "Zerillis").killed, false)
    eq(#list(ns).groups[1].rows, 11)
end)

test("secret values raise no errors", function()
    local ns = inside()
    local v = mock.secret()
    kill(v, v); ended(THEKA, "Theka the Martyr", v); FireEvent("BOSS_KILL", v, "Nobody In Particular")
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", v); FireEvent("CHAT_MSG_SYSTEM", v)
    mock.guids.target, mock.names.target, mock.dead.target, mock.players.target = v, v, true, v
    mock.lootSources, mock.uiMap, mock.subZone, mock.difficulty = { v }, v, v, v
    mock.lockNames = { { v, true }, { "Theka the Martyr", v } }
    FireEvent("PLAYER_TARGET_CHANGED"); FireEvent("LOOT_READY")
    FireEvent("ZONE_CHANGED"); FireEvent("UPDATE_INSTANCE_INFO")
    mock.dead.target = v; FireEvent("PLAYER_TARGET_CHANGED")
    eq(count(ns), "0/8")
end)

test("a secret outcome, life state, zone map, subzone or lock is skipped", function()
    local ns = inside("Scarlet Monastery")
    local yes, sub = setmetatable({}, {}), "Forlorn Cloister"
    mock.secrets[yes], mock.secrets[303], mock.secrets[sub] = true, true, true
    ended(444, "Interrogator Vishas", yes)
    mock.guids.target, mock.dead.target = creature(6490), yes
    FireEvent("PLAYER_TARGET_CHANGED")
    mock.uiMap, mock.subZone = 303, sub
    FireEvent("ZONE_CHANGED")
    C_RaidLocks.IsEncounterComplete = function() return yes end
    mock.lockNames = { { sub, yes } }
    FireEvent("UPDATE_INSTANCE_INFO")
    eq(#list(ns).groups, 4); eq(list(ns).killed, 0); eq(row(ns, "Azshir the Sleepless").killed, false)
end)

test("a hidden encounter ID still counts when the name can be read", function()
    local ns = inside()
    mock.secrets[ANTUSUL] = true
    kill(ANTUSUL, "Antu'sul")
    eq(count(ns), "1/8")
end)

-- Resets
test("after the reset message the next visit has a fresh list and its own times", function()
    local ns = inside()
    Tick(300); kill(ANTUSUL)
    leave(); Tick(30)
    FireEvent("CHAT_MSG_SYSTEM", "Uldaman has been reset.")
    Tick(30)
    FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.")
    Tick(20); enter("Zul'Farrak")
    eq(count(ns), "0/8"); eq(#ns.Session:Current().runs, 2)
    Tick(40); kill(ANTUSUL)
    eq(row(ns, "Antu'sul").at, 40)
end)

test("the same boss dying again over a minute later starts the list over", function()
    local ns = inside()
    Tick(100); kill(THEKA); kill(ANTUSUL)
    Tick(60); kill(ANTUSUL); eq(count(ns), "2/8")
    Tick(40); kill(ANTUSUL)
    eq(count(ns), "1/8"); eq(row(ns, "Theka the Martyr").killed, false); eq(row(ns, "Antu'sul").at, 0)
    Tick(50); kill(THEKA); eq(row(ns, "Theka the Martyr").at, 50)
end)

test("a boss seen again after coming back keeps what died since then", function()
    local ns = inside()
    Tick(100); kill(ANTUSUL); kill(597, "Early One")
    leave(); Tick(100); enter("Zul'Farrak") -- it was reset, but the message never came
    Tick(50); kill(UKORZ); Tick(50); kill(THEKA); Tick(50); kill(ANTUSUL)
    eq(count(ns), "3/8"); eq(row(ns, "Chief Ukorz Sandscalp").at, 50); eq(row(ns, "Antu'sul").at, 150)
end)

test("running back after a death isn't a new instance", function()
    local ns = inside()
    kill(ANTUSUL); leave(); Tick(70); enter("Zul'Farrak") -- reset here
    Tick(50); kill(UKORZ)
    mock.ghost = true; leave(); Tick(60); enter("Zul'Farrak"); mock.ghost = false
    kill(ANTUSUL)
    eq(count(ns), "2/8")
end)

test("a repeat with a hidden ID changes nothing", function()
    local ns = inside()
    kill(THEKA, "Theka the Martyr"); kill(ANTUSUL, "Antu'sul"); Tick(100)
    FireEvent("BOSS_KILL", mock.secret(), "Antu'sul")
    eq(count(ns), "2/8"); eq(row(ns, "Antu'sul").at, 0)
    mock.locks[UKORZ] = true; FireEvent("UPDATE_INSTANCE_INFO"); Tick(100)
    FireEvent("BOSS_KILL", mock.secret(), "Chief Ukorz Sandscalp")
    eq(count(ns), "3/8")
end)

test("a system message with a nameless run raises no error", function()
    local ns = inside()
    kill(ANTUSUL); ns.Session:ActiveRun().name = nil
    FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset."); eq(count(ns), "1/8")
end)

-- Runs
test("kills survive a reload and a disconnect", function()
    local ns = inside()
    Tick(90); kill(ANTUSUL); kill(4242, "Surprise Guest")
    ns = relog(0)
    eq(count(ns), "1/8"); eq(row(ns, "Antu'sul").at, 90); eq(row(ns, "Surprise Guest").killed, true)
    ns = relog(120)
    eq(count(ns), "1/8")
end)

test("the list hides outside and is back on return", function()
    local ns = inside()
    kill(ANTUSUL); leave()
    eq(list(ns), nil)
    Tick(60); enter("Zul'Farrak"); eq(count(ns), "1/8")
end)

test("battlegrounds and manual runs have no list", function()
    local ns = boot()
    mock.mapID = 209
    ns.Session:StartRun("Zul'Farrak", "manual"); kill(ANTUSUL)
    eq(list(ns), nil); eq(ns.Bosses:List(nil), nil)
    mock.matchState = 3
    enter("Warsong Gulch", "pvp"); kill(ANTUSUL)
    eq(ns.Session:ActiveRun().kind, "battleground"); eq(list(ns), nil)
end)

test("runs saved before this version, or with broken data, don't raise errors", function()
    local ns = boot()
    eq(ns.Bosses:List({ name = "Old", kind = "dungeon", played = 5 }), nil)
    eq(ns.Bosses:List({ name = "Odd", kind = "dungeon", bosses = "x" }), nil)
    eq(ns.Bosses:List({ name = "Odd", kind = "dungeon", bosses = { map = 209, kills = { e595 = 1 } } }).killed, 0)
    enter("Zul'Farrak")
    ns.Session:ActiveRun().bosses = nil
    ns = relog(0)
    eq(count(ns), "0/8"); kill(ANTUSUL); eq(count(ns), "1/8")
end)

-- Already dead
test("bosses the game says are dead are marked on entry, without a time", function()
    local ns = boot()
    mock.locks[ANTUSUL] = true
    mock.lockNames = { { "Theka the Martyr", true }, { "Chief Ukorz Sandscalp", false }, { "Nobody", true } }
    Tick(10); enter("Zul'Farrak")
    eq(count(ns), "2/8"); eq(row(ns, "Antu'sul").at, nil); eq(row(ns, "Theka the Martyr").killed, true)
    ok(mock.raidInfoRequests)
    mock.locks[UKORZ], mock.locks[ANTUSUL] = true, nil
    FireEvent("UPDATE_INSTANCE_INFO")
    eq(count(ns), "3/8"); eq(#list(ns).groups[1].rows, 11)
end)

test("a lock update just before the kill event keeps the kill's time", function()
    local ns = inside()
    Tick(200); mock.locks[ANTUSUL] = true; FireEvent("UPDATE_INSTANCE_INFO")
    kill(ANTUSUL); eq(row(ns, "Antu'sul").at, 200)
    mock.locks[THEKA] = true; FireEvent("UPDATE_INSTANCE_INFO")
    ended(mock.secret(), "Theka the Martyr"); eq(row(ns, "Theka the Martyr").at, 200)
end)

test("a lock update long after the last heartbeat and the kill event are one kill", function()
    local ns = inside()
    kill(THEKA); Tick(60)
    Tick(59, true) -- without the heartbeat
    mock.locks[ANTUSUL] = true; FireEvent("UPDATE_INSTANCE_INFO")
    Tick(2, true)
    kill(ANTUSUL); eq(count(ns), "2/8")
end)

test("an event during the loading screen out doesn't change the instance", function()
    local ns = inside("Dire Maul")
    kill(344, "Hydrospawn"); eq(#list(ns).groups, 1)
    mock.inInstance, mock.instanceType = false, "none"
    local instanceInfo = GetInstanceInfo
    GetInstanceInfo = function() return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
    FireEvent("UPDATE_INSTANCE_INFO"); leave()
    GetInstanceInfo = instanceInfo
    Tick(30); enter("Dire Maul"); eq(#list(ns).groups, 3)
end)

test("a name the lock spells differently still counts, a secret one doesn't", function()
    local ns = inside()
    ns.BossData[209].bosses[2].aka = "Theka"
    mock.lockNames = { { "Theka", true }, { "Antu'sul", mock.secret() } }
    FireEvent("UPDATE_INSTANCE_INFO")
    eq(row(ns, "Theka the Martyr").killed, true); eq(row(ns, "Antu'sul").killed, false)
end)

test("clients without the lock functions work", function()
    local ns = boot()
    C_RaidLocks, GetInstanceLockTimeRemaining, GetInstanceLockTimeRemainingEncounter, RequestRaidInfo = nil, nil, nil, nil
    C_Map, GetSubZoneText, GetLootSourceInfo, GetNumLootItems, UnitIsDead = nil, nil, nil, nil, nil
    enter("Scarlet Monastery")
    FireEvent("UPDATE_INSTANCE_INFO"); FireEvent("ZONE_CHANGED"); FireEvent("LOOT_OPENED"); FireEvent("PLAYER_TARGET_CHANGED")
    eq(#list(ns).groups, 4)
end)

-- Wings
test("every wing shows under its heading until the wing is known", function()
    local ns = inside("Scarlet Monastery")
    local l = list(ns)
    eq(#l.groups, 4); eq(l.groups[1].heading, "Graveyard"); eq(l.groups[4].heading, "Cathedral")
    eq(count(ns), "0/7")
end)

test("the zone map, the subzone or a kill tells the wing, and a reload keeps it", function()
    local ns = inside("Scarlet Monastery")
    mock.uiMap = 303; FireEvent("ZONE_CHANGED_NEW_AREA")
    eq(#list(ns).groups, 1); eq(list(ns).groups[1].heading, nil); eq(count(ns), "0/2")
    mock.uiMap = nil; mock.subZone = "Crusader's Chapel"; FireEvent("ZONE_CHANGED_INDOORS")
    ok(row(ns, "High Inquisitor Fairbanks"))
    mock.subZone = ""; FireEvent("ZONE_CHANGED_INDOORS")
    ns = relog(0); ok(row(ns, "High Inquisitor Fairbanks")); eq(#list(ns).groups, 1)
    kill(448, "Herod"); eq(count(ns), "1/1")
end)

test("a boss added by a kill stays with the wing it died in", function()
    local ns = inside("Scarlet Monastery")
    kill(4242, "Early Guest"); eq(#list(ns).groups, 5)
    mock.subZone = "Training Grounds"; FireEvent("ZONE_CHANGED")
    kill(4243, "Armory Guest"); ok(row(ns, "Armory Guest")); ok(row(ns, "Early Guest"))
    mock.subZone = "Crusader's Chapel"; FireEvent("ZONE_CHANGED")
    eq(row(ns, "Armory Guest"), nil)
end)

test("a wing only a kill can tell is forgotten on the way out, but not on a reload", function()
    local ns = inside("Dire Maul")
    eq(#list(ns).groups, 3)
    kill(344, "Hydrospawn"); eq(#list(ns).groups, 1)
    ns = relog(0); eq(#list(ns).groups, 1)
    leave(); Tick(30); enter("Dire Maul") -- maybe through another door
    eq(#list(ns).groups, 3); eq(list(ns).killed, 1)
end)

test("a wing the area can tell is kept on the way out, and a rare's death tells it too", function()
    local ns = inside("Scarlet Monastery")
    mock.guids.target, mock.dead.target = creature(6490), true -- Azshir, in the Graveyard
    FireEvent("PLAYER_TARGET_CHANGED")
    eq(#list(ns).groups, 1); ok(row(ns, "Azshir the Sleepless").killed)
    leave(); Tick(30); enter("Scarlet Monastery"); eq(#list(ns).groups, 1)
end)

test("a boss only one side can kill is listed for that side only", function()
    local ns = boot(function(m) m.faction = "Horde" end)
    enter("Ruins of Lordaeron"); ok(row(ns, "Lordaeron Captain"))
    ns = inside("Ruins of Lordaeron"); eq(row(ns, "Lordaeron Captain"), nil)
end)

test("the forbidden combat log events stay unregistered", function()
    inside(); eq(#mock.forbidden, 0)
end)

-- New session inside the instance
test("a new session inside a dungeon still shows the bosses already killed, without times", function()
    local ns = inside(); Tick(60); kill(ANTUSUL, "Antu'sul"); eq(count(ns), "1/8")
    ns.Session:NewSession()
    eq(count(ns), "1/8"); eq(row(ns, "Antu'sul").killed, true); eq(row(ns, "Antu'sul").at, nil)
    Tick(90); kill(THEKA, "Theka the Martyr"); eq(count(ns), "2/8"); eq(row(ns, "Theka the Martyr").at, 90)
end)

test("a boss carried into a new session that dies again later starts the list over", function()
    local ns = inside(); kill(ANTUSUL, "Antu'sul"); kill(THEKA, "Theka the Martyr"); ns.Session:NewSession()
    Tick(120); kill(ANTUSUL, "Antu'sul")
    eq(count(ns), "1/8"); eq(row(ns, "Antu'sul").at, 0); eq(row(ns, "Theka the Martyr").killed, false)
end)

-- Bosses without an encounter event: noticed when they die
local function record(ns, npc) return ns.Session:ActiveRun().bosses.kills["n" .. npc] end
-- How often BOSS_CHANGED fires from now on.
local function counter(ns)
    local n = { 0 }
    ns:On("BOSS_CHANGED", function() n[1] = n[1] + 1 end)
    return n
end
local DUSTWRAITH = 10081
local function corpse(unit, npc) mock.guids[unit], mock.dead[unit] = creature(npc or DUSTWRAITH), true end

test("UNIT_DIED marks a listed rare once", function()
    local ns = inside()
    local fired = counter(ns)
    FireEvent("UNIT_DIED", creature(DUSTWRAITH)); FireEvent("UNIT_DIED", creature(DUSTWRAITH)); Tick(1)
    eq(row(ns, "Dustwraith").killed, true); eq(record(ns, DUSTWRAITH).via, "died"); eq(fired[1], 1)
end)

test("the group's kill with a readable GUID marks it", function()
    local ns = inside()
    local fired = counter(ns)
    FireEvent("PARTY_KILL", "Player-1", creature(DUSTWRAITH)); Tick(1)
    eq(row(ns, "Dustwraith").killed, true); eq(record(ns, DUSTWRAITH).via, "died"); eq(fired[1], 1)
end)

test("UNIT_DIED counts no kill, and does nothing outside an instance or for a secret or a player", function()
    local ns = inside()
    local kills = ns.Session:Current().kills
    FireEvent("UNIT_DIED", creature(DUSTWRAITH))
    eq(ns.Session:Current().kills, kills)
    FireEvent("UNIT_DIED", mock.secret()); FireEvent("UNIT_DIED", nil)
    Tick(1); corpse("target", 10082)
    FireEvent("UNIT_DIED", "Player-4170-00005A1B"); Tick(1); eq(row(ns, "Zerillis").killed, false)
    ns = boot()
    corpse("target")
    FireEvent("UNIT_DIED", creature(DUSTWRAITH)); FireEvent("PLAYER_REGEN_ENABLED"); Tick(1)
    eq(ns.Session:ActiveRun(), nil)
end)

test("a body under the mouse, on the focus or on a party or raid member's target is found after a death", function()
    for _, case in ipairs({ { "mouseover", "mouseover" }, { "focus", "focus" }, { "party3target", "group" },
        { "raid27target", "group", true } }) do
        local ns = inside()
        mock.raid = case[3] or false
        local fired = counter(ns)
        corpse(case[1])
        FireEvent("UNIT_DIED", mock.secret()); Tick(1)
        eq(record(ns, DUSTWRAITH) and record(ns, DUSTWRAITH).via, case[2], case[1]); eq(fired[1], 1, case[1])
    end
end)

test("a death that shows a moment late is found by the second look", function()
    local ns = inside()
    mock.guids.party1target = creature(DUSTWRAITH)
    FireEvent("UNIT_DIED", mock.secret()); Tick(0.2)
    mock.dead.party1target = true; Tick(1)
    eq(row(ns, "Dustwraith").killed, true)
end)

test("a living unit is never marked", function()
    local ns = inside()
    for _, unit in ipairs({ "target", "mouseover", "focus", "party1target" }) do mock.guids[unit] = creature(DUSTWRAITH) end
    FireEvent("PARTY_KILL", "Player-1", creature(7789)); FireEvent("UNIT_DIED", mock.secret()); Tick(1)
    FireEvent("PLAYER_REGEN_ENABLED"); Tick(1)
    eq(row(ns, "Dustwraith").killed, false)
end)

test("a dead player with a rare's name on a group member's target doesn't count", function()
    local ns = inside()
    mock.guids.party1target, mock.dead.party1target = mock.secret(), true
    mock.names.party1target, mock.players.party1target = "Dustwraith", true
    FireEvent("UNIT_DIED", mock.secret()); Tick(1)
    eq(row(ns, "Dustwraith").killed, false)
end)

test("what was hidden during the fight is found when combat ends", function()
    local ns = inside()
    local guid, dead = mock.secret(), mock.secret()
    mock.guids.target, mock.dead.target, mock.names.target = guid, dead, mock.secret()
    FireEvent("PARTY_KILL", mock.secret(), mock.secret()); Tick(1)
    eq(row(ns, "Dustwraith").killed, false)
    FireEvent("PLAYER_REGEN_ENABLED")
    corpse("target"); Tick(1) -- readable a moment after combat
    eq(row(ns, "Dustwraith").killed, true); eq(record(ns, DUSTWRAITH).via, "target")
end)

test("the look after combat happens once, and not after leaving", function()
    local ns = inside()
    FireEvent("UNIT_DIED", mock.secret()); Tick(1)
    FireEvent("PLAYER_REGEN_ENABLED"); Tick(1)
    corpse("target"); FireEvent("PLAYER_REGEN_ENABLED"); Tick(1)
    eq(row(ns, "Dustwraith").killed, false)
    mock.dead.target = false
    FireEvent("UNIT_DIED", mock.secret()); Tick(1)
    leave(); Tick(30); enter("Zul'Farrak")
    mock.dead.target = true; FireEvent("PLAYER_REGEN_ENABLED"); Tick(1)
    eq(row(ns, "Dustwraith").killed, false)
end)

test("each way of seeing a kill is saved with it", function()
    local ns = inside()
    kill(ANTUSUL); eq(ns.Session:ActiveRun().bosses.kills["e" .. ANTUSUL].via, "encounter")
    corpse("target"); FireEvent("PLAYER_TARGET_CHANGED"); eq(record(ns, DUSTWRAITH).via, "target")
    corpse("mouseover", 10082); FireEvent("UPDATE_MOUSEOVER_UNIT"); eq(record(ns, 10082).via, "mouseover")
    mock.lootSources = { creature(10080) }; FireEvent("LOOT_OPENED"); eq(record(ns, 10080).via, "loot")
    ns = inside()
    FireEvent("CHAT_MSG_COMBAT_XP_GAIN", "Dustwraith dies, you gain 310 experience.")
    eq(record(ns, DUSTWRAITH).via, "xp")
    mock.locks[THEKA] = true; FireEvent("UPDATE_INSTANCE_INFO")
    eq(ns.Session:ActiveRun().bosses.kills["e" .. THEKA].via, "lock")
    ns.Session:NewSession()
    eq(record(ns, DUSTWRAITH).via, "xp")
end)

test("a hidden loot GUID with a readable dead unit marks the boss", function()
    for _, unit in ipairs({ "softinteract", "mouseover", "target" }) do
        local ns = inside()
        mock.guids[unit], mock.dead[unit], mock.names[unit] = mock.secret(), true, "Dustwraith"
        mock.lootSources = { mock.secret() }
        FireEvent("LOOT_OPENED")
        eq(row(ns, "Dustwraith").killed, true, unit)
        eq(ns.Session:ActiveRun().bosses.kills["n" .. DUSTWRAITH].via, "loot", unit)
    end
end)

test("hidden loot with only secrets or a living unit marks nothing", function()
    local ns = inside()
    mock.lootSources = { mock.secret() }
    mock.guids.target, mock.dead.target, mock.names.target = mock.secret(), mock.secret(), mock.secret()
    FireEvent("LOOT_READY")
    mock.guids.mouseover, mock.dead.mouseover, mock.names.mouseover = mock.secret(), true, mock.secret()
    mock.guids.softinteract, mock.names.softinteract = mock.secret(), "Dustwraith" -- alive
    FireEvent("LOOT_OPENED")
    eq(row(ns, "Dustwraith").killed, false)
end)

test("the soft interact body is found after a death", function()
    local ns = inside()
    corpse("softinteract")
    FireEvent("UNIT_DIED", mock.secret()); Tick(1)
    eq(record(ns, DUSTWRAITH).via, "softinteract")
end)

test("hidden GUIDs of deaths and loot are counted on the run", function()
    local ns = inside()
    local function hidden() return ns.Session:ActiveRun().bosses.hidden end
    FireEvent("UNIT_DIED", creature(7789)); eq(hidden(), nil)
    FireEvent("UNIT_DIED", mock.secret()); FireEvent("PARTY_KILL", mock.secret(), mock.secret())
    eq(hidden().died, 2)
    mock.lootSources = { mock.secret(), creature(7789) }
    FireEvent("LOOT_OPENED"); eq(hidden().loot, 1); eq(hidden().died, 2)
    ns.Session:ActiveRun().bosses.hidden = { died = "x" }
    FireEvent("UNIT_DIED", mock.secret()); eq(hidden().died, 1)
    ns.Session:ActiveRun().bosses.hidden = 5
    FireEvent("LOOT_OPENED"); eq(hidden().loot, 1)
end)

-- A boss that dies in another boss's fight (Gyth, in Warchief Rend Blackhand's)
local REND, GYTH = 3063, 10339
local function spire()
    local ns = boot()
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID, mock.subZone =
        true, "party", "Blackrock Spire", 229, "Blackrock Stadium"
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
    return ns
end
local function kills(ns) return ns.Session:ActiveRun().bosses.kills end
local function rend() kill(REND, "Warchief Rend Blackhand") end

test("Rend's encounter marks him and Gyth at the same second, telling the addon once", function()
    local ns = spire()
    Tick(600)
    local fired = counter(ns)
    ended(REND, "Warchief Rend Blackhand", 0); eq(row(ns, "Gyth").killed, false)
    rend()
    eq(row(ns, "Gyth").at, 600); eq(row(ns, "Warchief Rend Blackhand").at, 600)
    eq(kills(ns)["n" .. GYTH].via, "encounter"); eq(kills(ns)["n" .. GYTH].id, nil); eq(fired[1], 1)
end)

test("Gyth's body seen or reported after Rend's fight changes nothing", function()
    local ns = spire()
    Tick(600); rend(); Tick(120)
    local fired = counter(ns)
    corpse("mouseover", GYTH); FireEvent("UPDATE_MOUSEOVER_UNIT")
    mock.lootSources = { creature(GYTH) }; FireEvent("LOOT_OPENED")
    FireEvent("UNIT_DIED", creature(GYTH)); Tick(1)
    eq(row(ns, "Gyth").at, 600); eq(row(ns, "Warchief Rend Blackhand").at, 600); eq(fired[1], 0)
end)

test("an earlier sighting of Gyth keeps its own time", function()
    local ns = spire()
    Tick(600); FireEvent("UNIT_DIED", creature(GYTH)); Tick(22); rend()
    eq(row(ns, "Gyth").at, 600); eq(row(ns, "Warchief Rend Blackhand").at, 622)
end)

test("a second Rend kill after a reset moves both to the new list", function()
    local ns = spire()
    rend(); Tick(30); kill(3062, "Pyroguard Emberseer"); Tick(600); rend()
    eq(row(ns, "Pyroguard Emberseer").killed, false)
    eq(row(ns, "Gyth").at, 0); eq(row(ns, "Warchief Rend Blackhand").at, 0)
end)

test("a second Rend kill after coming back splits the run with both in the new one", function()
    local ns = spire()
    Tick(60); rend()
    local old = ns.Session:ActiveRun()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false); Tick(120)
    mock.inInstance, mock.instanceType, mock.mapID = true, "party", 229
    FireEvent("PLAYER_ENTERING_WORLD", false, false); Tick(90)
    rend()
    local new = ns.Session:ActiveRun()
    ok(new ~= old, "no new run")
    ok(row(ns, "Gyth").killed and row(ns, "Warchief Rend Blackhand").killed)
    eq(row(ns, "Gyth").at, row(ns, "Warchief Rend Blackhand").at)
    ok(old.bosses.kills["n" .. GYTH] and old.bosses.kills["e" .. REND])
end)

---------------------------------------------------------------------------
-- Dying and running back as a ghost
local OMOKK, EMBERSEER = 267, 3062
local UPPER, LOWER = "Hall of Binding", "Hordemar City"

local function walk(subZone) mock.subZone = subZone; FireEvent("ZONE_CHANGED") end
local function die() mock.ghost = true; leave() end
local function back(subZone, name)
    mock.subZone = subZone or ""
    enter(name or "Blackrock Spire")
    mock.ghost = false; FireEvent("PLAYER_UNGHOST")
end
-- Upper Blackrock Spire with one boss dead.
local function spire()
    local ns = inside("Blackrock Spire")
    walk(UPPER); kill(EMBERSEER, "Pyroguard Emberseer")
    return ns
end
local function wing(ns) return ns.Session:ActiveRun().bosses.wing end
local function held(ns) return ns.Session:ActiveRun().bosses.hold end

test("a ghost outside keeps the list", function()
    local ns = spire()
    local before = count(ns)
    die(); Tick(1)
    eq(count(ns), before); eq(ns.LiveWindow.bosses.killed, 1)
end)

test("a ghost flag that comes after the zone change brings the list back at once", function()
    local ns = spire()
    mock.dead.player = true; leave(); Tick(1)
    eq(ns.LiveWindow.bosses, nil)
    mock.dead.player, mock.ghost = false, true; FireEvent("PLAYER_ALIVE")
    eq(ns.LiveWindow.bosses.killed, 1); eq(held(ns), "Upper Spire")
end)

test("a ghost flag set before the zone change keeps the list", function()
    local ns = spire()
    mock.ghost = true; FireEvent("PLAYER_ALIVE"); leave()
    eq(list(ns).killed, 1)
end)

test("raised outside hides the list", function()
    local ns = spire()
    die(); Tick(1)
    mock.ghost = false; FireEvent("PLAYER_UNGHOST")
    eq(list(ns), nil); eq(ns.LiveWindow.bosses, nil)
end)

test("a hidden or missing ghost answer counts as alive", function()
    local ns = spire()
    die()
    mock.ghost = mock.secret(); eq(list(ns), nil)
    mock.ghost = nil; eq(list(ns), nil)
end)

test("walking out alive still hides the list", function()
    local ns = spire()
    leave(); eq(list(ns), nil); eq(held(ns), nil)
end)

test("a ghost running back through a Lower Spire subzone keeps Upper Spire", function()
    local ns = spire()
    local before = count(ns)
    die(); back(LOWER); walk(LOWER)
    eq(wing(ns), "Upper Spire"); eq(count(ns), before)
end)

test("reaching an Upper Spire subzone releases the wing, then walking switches it", function()
    local ns = spire()
    die(); back(LOWER); walk(UPPER)
    eq(held(ns), nil); walk(LOWER); eq(wing(ns), "Lower Spire")
end)

test("a Lower Spire kill releases the wing", function()
    local ns = spire()
    die(); back(LOWER)
    kill(OMOKK, "Highlord Omokk")
    eq(wing(ns), "Lower Spire"); eq(held(ns), nil)
    walk(UPPER); walk(LOWER); eq(wing(ns), "Lower Spire")
end)

test("a Lower Spire rare seen dead releases the wing", function()
    local ns = spire()
    die(); back(LOWER)
    mock.guids.target, mock.dead.target = creature(9219), true; FireEvent("PLAYER_TARGET_CHANGED")
    eq(wing(ns), "Lower Spire"); eq(held(ns), nil)
end)

test("with no kill in the wing it is detected as before", function()
    local ns = inside("Blackrock Spire")
    walk(UPPER); die(); back(LOWER)
    eq(held(ns), nil); eq(wing(ns), "Lower Spire")
end)

test("the wing is still held after a reload or a relog on the way back", function()
    for _, seconds in ipairs({ 0, 60 }) do
        local ns = spire()
        die(); ns = relog(seconds)
        eq(list(ns).killed, 1); back(LOWER)
        ns = relog(seconds); walk(LOWER)
        eq(wing(ns), "Upper Spire"); eq(held(ns), "Upper Spire")
        walk(UPPER); eq(held(ns), nil)
    end
end)

test("a second death on the way back keeps working", function()
    local ns = spire()
    die(); back(LOWER); die(); eq(list(ns).killed, 1); back(LOWER)
    eq(wing(ns), "Upper Spire"); walk(UPPER); eq(held(ns), nil)
end)

test("leaving alive and coming back detects the wing as before", function()
    local ns = spire()
    leave(); mock.subZone = LOWER; enter("Blackrock Spire")
    eq(wing(ns), "Lower Spire")
end)

test("walking out alive during a hold drops it", function()
    local ns = spire()
    die(); back(LOWER); leave(); eq(held(ns), nil)
    enter("Blackrock Spire"); eq(wing(ns), "Lower Spire")
end)

test("raised outside, the walk back keeps the wing where wings share an entrance", function()
    local ns = spire()
    die(); mock.ghost = false; FireEvent("PLAYER_UNGHOST")
    back(LOWER)
    eq(wing(ns), "Upper Spire")
end)

test("a broken held wing is harmless and old records work", function()
    for _, bad in ipairs({ 5, true, {}, "Nowhere" }) do
        local ns = spire()
        ns.Session:ActiveRun().bosses.hold = bad
        walk(LOWER)
        eq(wing(ns), "Lower Spire"); eq(held(ns), nil)
    end
end)

test("a ghost keeps the wing where only a kill tells it", function()
    local ns = inside("Dire Maul")
    kill(2792, "Pusillin")
    die(); eq(wing(ns), "East"); eq(list(ns).total, 5)
    back("", "Dire Maul"); eq(wing(ns), "East")
end)

test("raised outside, a wing only a kill tells is forgotten", function()
    local ns = inside("Dire Maul")
    kill(2792, "Pusillin")
    die(); mock.ghost = false; FireEvent("PLAYER_UNGHOST")
    eq(wing(ns), nil); eq(held(ns), nil)
end)

test("a wing the map names ends the hold", function()
    local ns = inside("Scarlet Monastery")
    kill(444, "Interrogator Vishas")
    die(); eq(held(ns), "Graveyard")
    mock.uiMap = 304; back("", "Scarlet Monastery")
    eq(wing(ns), "Armory"); eq(held(ns), nil)
end)

test("a reset message during a hold leaves no hold", function()
    local ns = spire()
    die(); back(LOWER)
    FireEvent("CHAT_MSG_SYSTEM", "Blackrock Spire has been reset.")
    eq(held(ns), nil); eq(count(ns):match("^%d+"), "0")
end)

test("a split run takes no hold along and leaves none behind", function()
    local ns = spire()
    leave(); Tick(20); mock.subZone = UPPER; enter("Blackrock Spire")
    die(); back(LOWER)
    FireEvent("CHAT_MSG_SYSTEM", "Blackrock Spire has been reset.")
    local runs = ns.Session:Current().runs
    eq(#runs, 2); eq(runs[1].bosses.hold, nil); eq(held(ns), nil)
end)

test("a new session during a hold keeps it", function()
    local ns = spire()
    die(); back(LOWER)
    ns.Session:NewSession()
    eq(wing(ns), "Upper Spire"); eq(held(ns), "Upper Spire")
    walk(UPPER); eq(held(ns), nil)
end)
