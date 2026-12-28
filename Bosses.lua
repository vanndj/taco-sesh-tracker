-- Taco Sesh Tracker: which bosses of the current dungeon or raid are dead.
-- Fires BOSS_CHANGED when what List() returns has changed.
--
-- Kills come from ENCOUNTER_END and BOSS_KILL. Rares and a few bosses have neither, so those are
-- recognized when they die (the GUID in KILL and UNIT_DIED), by their XP message, as a dead unit
-- (target, mouseover, focus, soft interact, a group member's target), and by looting them.
-- Inside instances any of that can be a secret value: check it before comparing or indexing. The
-- units are looked at again when combat ends, when the values may be readable.
--
-- Saved on the run, so it survives a reload, a disconnect and a trip outside:
--   run.bosses = { map, wing, since = run.played when the instance was last reset,
--                  left = true while outside, entered = the run's clock at the last return and
--                  enteredPlayed = run.played then,
--                  kills = { [key] = { at, on, name, wing, id, via } },
--                  hidden = { died, loot }, hold }
--   hold: the wing kept while the player runs back after dying, when it has a kill; missing
--   otherwise. Wings can share an entrance, so the way back may cross another wing. It goes once
--   the player is in that wing again, something dies in another one, or the map names a wing.
--   hidden: how many reports of a death and of a loot source had a hidden GUID (one death or body can
--   be reported twice). Missing until it happens; only there to find out what the client hides.
--   at: seconds into the run, nil for a boss that was dead before; on: the run's clock when
--   recorded. That is Session.Clock: run.played and the pauses, so it tells the order of things in a
--   paused run too;
--   id: the encounter that was reported, nil if it was recognized some other way;
--   via: how it was recognized: "encounter", "died" (the GUID of a death), "target", "mouseover",
--   "focus", "softinteract", "group" (a group member's target), "xp", "loot" or "lock" (the game says
--   it is dead).
--   Older records have none. Only there to find out what works in game; nothing shows it.
local _, ns = ...
local B = ns:NewModule("Bosses")

B.REPEAT = 60      -- the same boss dying again later than this means a new instance
B.DEATH_DELAY = 0.5 -- a target can still be alive for a moment when its death is reported

---------------------------------------------------------------------------
-- The run and its record
---------------------------------------------------------------------------
-- v when it is text addon code may use and isn't empty, otherwise nil.
local function plainText(v)
    if ns.Secret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- Whether the game says yes; a secret answer is no.
local function isTrue(v)
    return not ns.Secret(v) and v and true or false
end

local function isGhost()
    return UnitIsGhost ~= nil and isTrue(UnitIsGhost("player"))
end

local function clock(run) return ns.Session.Clock(run) end

local function isInstanceRun(run)
    return type(run) == "table" and (run.kind == "dungeon" or run.kind == "raid")
end

-- The run of the instance the player is in right now, or nil.
local function insideRun()
    if not ns.ready then return nil end
    local run = ns.Session:ActiveRun()
    return isInstanceRun(run) and not run.leftAt and run or nil
end

-- The run's record, made if it is missing or broken.
local function record(run)
    if type(run.bosses) ~= "table" then run.bosses = {} end
    local b = run.bosses
    if type(b.kills) ~= "table" then b.kills = {} end
    b.since = tonumber(b.since) or 0
    return b
end

local function dataOf(b)
    return b.map ~= nil and ns.BossData[b.map] or nil
end

local function killOf(b, key)
    local kill = type(b.kills) == "table" and b.kills[key]
    return type(kill) == "table" and kill or nil
end

-- The wing something just died in. Another one than the held wing ends the hold.
local function setWing(b, wing)
    b.wing = wing
    if b.hold ~= wing then b.hold = nil end
end

local function hasKillIn(b, wing)
    for key in pairs(b.kills) do
        local kill = killOf(b, key)
        if kill and kill.wing == wing then return true end
    end
    return false
end

local function keyOf(boss)
    return boss.encounter and "e" .. boss.encounter or boss.npc and "n" .. boss.npc or "b" .. boss.name
end

local function hasEncounter(boss, id)
    if boss.encounter == id then return true end
    for _, other in ipairs(boss.also or {}) do
        if other == id then return true end
    end
    return false
end

local function isNamed(boss, name)
    return boss.name == name or boss.aka == name
end

-- The listed boss an encounter belongs to. Its name only decides where the data has no ID to
-- compare, or where the game hides the ID.
local function findEncounter(data, id, name)
    for _, boss in ipairs(data and data.bosses or {}) do
        if id and hasEncounter(boss, id) then return boss end
    end
    if not name then return nil end
    for _, boss in ipairs(data and data.bosses or {}) do
        if isNamed(boss, name) and not (id and boss.encounter) then return boss end
    end
end

-- The boss with this NPC ID or name, among those that may die without an encounter event.
local function findCreature(data, npc, name)
    for _, boss in ipairs(data and data.bosses or {}) do
        if (boss.rare or not boss.encounter)
            and ((npc and boss.npc == npc) or (name and isNamed(boss, name))) then return boss end
    end
end

-- A boss died again, so the instance is a new one. If the player has been outside since the first
-- kill, it was new on the way back in, and what died after that stays.
local function startOver(b, kill, played)
    local entered = tonumber(b.entered)
    if not entered or (tonumber(kill.on) or 0) >= entered then
        b.kills, b.since, b.hold = {}, played, nil
        return
    end
    local since = tonumber(b.enteredPlayed) or entered
    local kills, late = {}, math.max(0, since - b.since)
    for key in pairs(b.kills) do
        local other = killOf(b, key)
        if other and (tonumber(other.on) or 0) >= entered then
            kills[key] = other
            other.at = tonumber(other.at) and math.max(0, other.at - late)
        end
    end
    b.kills, b.since, b.hold = kills, since, nil
end

-- Puts a kill on the record. Returns whether that changed anything.
local function add(run, key, name, wing, id, via)
    local b = record(run)
    local kill = killOf(b, key)
    local gap = kill and clock(run) - (tonumber(kill.on) or 0) or 0
    if kill and gap <= B.REPEAT then
        if kill.at then return false end
        kill.at, kill.id, kill.via = math.max(0, run.played - b.since), id, via -- the lock update came first
        return true
    end
    if kill then
        if not id or (kill.id and kill.id ~= id) then return false end
        startOver(b, kill, run.played)
    end
    b.kills[key] = { at = run.played - b.since, on = clock(run), name = name, wing = wing, id = id, via = via }
    return true
end

-- The instance was reset while the player was out: a new run takes over from their return, with
-- what has died since. Returns the run that now counts; `run` itself when there was no return.
-- `died`: the earlier kill of the boss whose second death showed the reset.
local function splitRun(run, died)
    local leftWing = run.visit and run.visit.before.wing
    -- The player was also out on an earlier trip after that boss died. The reset may have been then,
    -- with part of the next instance in the old run: neither run counts as a clear.
    local unsure = died and run.visit and (tonumber(run.visit.earlier) or -1) >= (tonumber(died.on) or 0)
    local old, new, visit = ns.Session:SplitRun()
    if not new then return run end
    local since, played = clock(visit), visit.played -- the return, by the clock and in played time
    local from, b = record(old), record(new)
    b.map, b.wing = from.map, from.wing
    for key in pairs(from.kills) do
        local kill = killOf(from, key)
        if kill and (tonumber(kill.on) or 0) >= since then
            from.kills[key] = nil
            kill.on = kill.on - since
            if tonumber(kill.at) then kill.at = math.max(0, kill.at + from.since - played) end
            b.kills[key] = kill
        elseif kill and (tonumber(kill.again) or -1) >= since then
            -- Seen dead again since the return, which only now counts as its death.
            local on = kill.again - since
            local at = tonumber(kill.againPlayed) and math.max(0, kill.againPlayed - played) or on
            b.kills[key] = { at = at, on = on, name = kill.name, wing = kill.wing, via = kill.againVia }
        end
        if kill then kill.again, kill.againPlayed, kill.againVia = nil, nil, nil end
    end
    from.wing, from.left, from.entered, from.enteredPlayed, from.hold = leftWing or from.wing, nil, nil, nil, nil
    if unsure then from.unsure, b.unsure = true, true end
    return new
end

-- The earlier kill, when this death shows that the instance was reset while the player was out:
-- what dies only once in an instance was already dead before they came back. The same signal that
-- starts the list over (add), for optional, rare and unlisted bosses too.
local function diedBefore(run, key, id)
    if not (run.visit and id) then return nil end
    local kill = killOf(record(run), key)
    if not kill or (kill.id and kill.id ~= id) then return nil end
    local on = tonumber(kill.on) or 0
    if clock(run) - on > B.REPEAT and on < clock(run.visit) then return kill end
end

-- A new session in the same instance: what died in `old` is still dead in `run`, as dead before.
function B:CarryOver(old, run)
    if not (isInstanceRun(run) and type(old.bosses) == "table") then return end
    local from, b = old.bosses, record(run)
    b.map, b.wing = b.map or from.map, b.wing or from.wing
    -- Still on the way back: the new run may already have looked at where the player stands.
    if from.hold ~= nil and from.hold == from.wing then b.wing, b.hold = from.wing, from.hold end
    for key in pairs(type(from.kills) == "table" and from.kills or {}) do
        local kill = killOf(from, key)
        if kill and not killOf(b, key) then
            b.kills[key] = { on = clock(run), name = kill.name, wing = kill.wing, id = kill.id, via = kill.via }
        end
    end
    B:Remember({ bosses = { past = from.past } }, run)
    ns:Fire("BOSS_CHANGED")
end

-- What died in `old`, an earlier run of what may be the same instance or a new one: `past` of the new
-- run's record, by key. The next death of one of these tells which (knowPast).
function B:Remember(old, run)
    local from = type(old.bosses) == "table" and old.bosses or {}
    local past
    for _, list in ipairs({ type(from.kills) == "table" and from.kills or {}, type(from.past) == "table" and from.past or {} }) do
        for key in pairs(list) do
            past = past or {}
            past[key] = true
        end
    end
    if past then record(run).past = past end
end

-- A boss died. If it was dead before the run and the player hasn't been out since, the instance was new when
-- the run began. If they have, it may have been reset in the middle of the run, which then is no clear.
local function knowPast(run, key)
    local b = record(run)
    if type(b.past) ~= "table" or not b.past[key] then return end
    if run.visit then b.unsure = true end
    b.past = nil
end

---------------------------------------------------------------------------
-- Kills
---------------------------------------------------------------------------
-- Brings the run's played time up to date first: the heartbeat only does that once a minute.
local function tick()
    ns.Session:Tick()
    return insideRun()
end

function B:OnEncounter(id, name)
    id, name = ns.PlainNumber(id), plainText(name)
    if not (id or name) or not insideRun() then return end
    local run = tick()
    if not run then return end
    local b = record(run)
    local boss = findEncounter(dataOf(b), id, name)
    if not boss and not name then return end
    local key = boss and keyOf(boss) or id and "e" .. id or "b" .. name
    local split = diedBefore(run, key, id)
    if split then run = splitRun(run, split); b = record(run) end
    knowPast(run, key)
    local changed
    if boss then
        changed = add(run, key, boss.name, boss.wing, id, "encounter")
        if boss.wing then
            changed = changed or b.wing ~= boss.wing
            setWing(b, boss.wing)
        end
        -- What died in this fight. Without an ID of its own it never shows a reset: the encounter's does.
        for _, other in ipairs(dataOf(b).bosses) do
            if other.with and hasEncounter(boss, other.with)
                and add(run, keyOf(other), other.name, other.wing, nil, "encounter") then changed = true end
        end
    else
        changed = add(run, key, name, b.wing, id, "encounter")
    end
    if split then ns:Fire("RUN_CHANGED", run) end
    if changed then ns:Fire("BOSS_CHANGED") end
end

-- Notes on the run that the client hid the GUID of a "died" or "loot" report.
local function countHidden(what)
    local run = insideRun()
    if not run then return end
    local b = record(run)
    if type(b.hidden) ~= "table" then b.hidden = {} end
    b.hidden[what] = (tonumber(b.hidden[what]) or 0) + 1
end

-- A creature that is certainly dead.
function B:OnDeadCreature(npc, name, via)
    if not (npc or name) then return end
    local run = insideRun()
    if not run then return end
    local b = record(run)
    local boss = findCreature(dataOf(b), npc, name)
    if not boss then return end
    local kill = killOf(b, keyOf(boss))
    if kill then
        -- Dead from before the last return. It may be the same body, so this shows no reset, but
        -- should one show later, this was its death in the new instance (splitRun).
        local visit = run.visit
        local since = visit and clock(visit)
        if visit and (tonumber(kill.on) or 0) < since and (tonumber(kill.again) or -1) < since
            and tick() then kill.again, kill.againPlayed, kill.againVia = clock(run), run.played, via end
        return
    end
    run = tick()
    if not run then return end
    local key = keyOf(boss)
    if via == "died" or via == "xp" then knowPast(run, key) end
    if add(run, key, boss.name, boss.wing, nil, via) then
        if type(b.past) == "table" and b.past[key] then killOf(b, key).at = nil end -- a body, maybe from the run before
        if boss.wing then setWing(b, boss.wing) end
        ns:Fire("BOSS_CHANGED")
    end
end

ns:RegisterEvent("ENCOUNTER_END", function(_, id, name, _, _, success)
    if ns.PlainNumber(success) == 1 then B:OnEncounter(id, name) end
end)
ns:RegisterEvent("BOSS_KILL", function(_, id, name) B:OnEncounter(id, name) end)

-- The NPC ID in a creature's GUID. nil for players, pets and objects, whose number means something else.
local function npcOf(guid)
    guid = plainText(guid)
    local kind, npc = (guid or ""):match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    return (kind == "Creature" or kind == "Vehicle") and tonumber(npc) or nil
end

local function checkUnit(unit, via)
    if not UnitIsDead or not insideRun() then return end
    if UnitExists then
        local exists = UnitExists(unit)
        if not ns.Secret(exists) and not exists then return end
    end
    if not isTrue(UnitIsDead(unit)) then return end
    -- A player or a pet can have a rare's name.
    if UnitIsPlayer and isTrue(UnitIsPlayer(unit)) then return end
    if UnitPlayerControlled and isTrue(UnitPlayerControlled(unit)) then return end
    local guid = UnitGUID(unit)
    local npc = npcOf(guid)
    if npc or ns.Secret(guid) then B:OnDeadCreature(npc, plainText((UnitName(unit))), via or unit) end
end
ns:RegisterEvent("PLAYER_TARGET_CHANGED", function() checkUnit("target") end)
ns:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() checkUnit("mouseover") end)

local PARTY, RAID = {}, {} -- the units for the group members' targets
for i = 1, 4 do PARTY[i] = "party" .. i .. "target" end
for i = 1, 40 do RAID[i] = "raid" .. i .. "target" end

-- Every unit that could be the body of what just died.
local function checkUnits()
    if not insideRun() then return end
    checkUnit("target")
    checkUnit("mouseover")
    checkUnit("focus")
    checkUnit("softinteract")
    for _, unit in ipairs(IsInRaid and IsInRaid() and RAID or PARTY) do checkUnit(unit, "group") end
end

local checking, again, looked
local function checkLater()
    checking, again = true, nil
    C_Timer.After(B.DEATH_DELAY, function()
        checking = nil
        checkUnits()
        if again then checkLater() end -- something else died while this was waiting
    end)
end

local unseen -- the run something died in since combat last ended: its values may have been hidden

-- Something died: look now, and again in a moment.
local function onDeath()
    local run = insideRun()
    if not run then return end
    unseen = run
    -- Many can die at once, and one death is often reported twice.
    if looked ~= GetTime() then
        looked = GetTime()
        checkUnits()
    end
    if checking then again = true else checkLater() end
end

ns:On("KILL", function(guid)
    local npc = npcOf(guid)
    if npc then B:OnDeadCreature(npc, nil, "died") end
    if not guid then countHidden("died") end -- KILL(nil): hidden
    onDeath()
end)

-- Also reports what someone else killed. It counts no kill (Kills.lua does that).
ns:RegisterEvent("UNIT_DIED", function(_, guid)
    local npc = npcOf(guid)
    if npc then
        B:OnDeadCreature(npc, nil, "died")
    elseif plainText(guid) then
        return -- a player or a pet
    elseif ns.Secret(guid) then
        countHidden("died")
    end
    onDeath()
end)

ns:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    local run = unseen
    unseen = nil
    if not run or run ~= insideRun() then return end
    checkUnits()
    C_Timer.After(B.DEATH_DELAY, checkUnits)
end)

-- The kill XP messages, without what follows the amount: that differs with rest and group.
local xpPatterns
local function buildXPPatterns()
    xpPatterns = {}
    for _, bonus in ipairs({ "FIRSTPERSON", "EXHAUSTION1", "EXHAUSTION2", "EXHAUSTION4", "EXHAUSTION5" }) do
        for _, group in ipairs({ "", "_GROUP", "_RAID" }) do
            local fmt = _G["COMBATLOG_XPGAIN_" .. bonus .. group]
            if type(fmt) == "string" and fmt ~= "" then
                xpPatterns[#xpPatterns + 1] = ns.Loot.BuildPattern(fmt):gsub("%$$", "")
            end
        end
    end
end

ns:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN", function(_, text)
    text = plainText(text)
    if not text or not insideRun() then return end
    if not xpPatterns then buildXPPatterns() end
    for _, pattern in ipairs(xpPatterns) do
        -- Some languages put the amount first, so any of the parts may be the name.
        for _, part in ipairs({ text:match(pattern) }) do B:OnDeadCreature(nil, part, "xp") end
    end
end)

-- Loot comes from a body, except when a rogue picks the pocket of a living target.
local function isPickpocketed(guid)
    local target = UnitGUID("target")
    return not ns.Secret(target) and target == guid and not (UnitIsDead and isTrue(UnitIsDead("target")))
end

local function checkLoot()
    if not (GetNumLootItems and GetLootSourceInfo) or not insideRun() then return end
    local unknown = false
    for slot = 1, ns.PlainNumber(GetNumLootItems()) or 0 do
        local sources = { GetLootSourceInfo(slot) } -- guid, quantity, guid, quantity, ...
        if #sources == 0 then unknown = true end
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if ns.Secret(guid) then
                unknown = true
                countHidden("loot")
            else
                local npc = npcOf(guid)
                if npc and not isPickpocketed(guid) then B:OnDeadCreature(npc, nil, "loot") end
            end
        end
    end
    -- The body is then usually one of these. It still has to be dead, so no pickpocket counts.
    if unknown then
        checkUnit("softinteract", "loot")
        checkUnit("mouseover", "loot")
        checkUnit("target", "loot")
    end
end
ns:RegisterEvent("LOOT_READY", checkLoot)
ns:RegisterEvent("LOOT_OPENED", checkLoot)

---------------------------------------------------------------------------
-- The instance: which one, which wing, what was dead before, and resets
---------------------------------------------------------------------------
-- The wing the player stands in, as far as the game tells, and whether the map says so.
local function currentWing(data)
    local map = C_Map and C_Map.GetBestMapForUnit and ns.PlainNumber(C_Map.GetBestMapForUnit("player"))
    local wing = map and data.zones and data.zones[map]
    if wing then return wing, true end
    local area = GetSubZoneText and plainText(GetSubZoneText())
    return area and data.areas and data.areas[area]
end

-- Marks the bosses the game says are dead. They may have died long before, so without a time.
local function checkLocks(run)
    local b = record(run)
    local data = dataOf(b)
    if not data then return false end
    local dead = {}
    local difficulty = ns.PlainNumber((select(3, GetInstanceInfo())))
    if C_RaidLocks and C_RaidLocks.IsEncounterComplete and difficulty then
        for _, boss in ipairs(data.bosses) do
            local done = boss.encounter and C_RaidLocks.IsEncounterComplete(b.map, boss.encounter, difficulty)
            if not ns.Secret(done) and done then dead[boss] = true end
        end
    end
    if GetInstanceLockTimeRemaining and GetInstanceLockTimeRemainingEncounter then
        for i = 1, ns.PlainNumber((select(3, GetInstanceLockTimeRemaining()))) or 0 do
            local name, _, killed = GetInstanceLockTimeRemainingEncounter(i)
            if not ns.Secret(killed) and killed then
                local boss = findEncounter(data, nil, plainText(name))
                if boss then dead[boss] = true end
            end
        end
    end
    local changed = false
    for boss in pairs(dead) do
        local key = keyOf(boss)
        if not killOf(b, key) then
            b.kills[key] = { on = clock(run), name = boss.name, wing = boss.wing, via = "lock" }
            changed = true
        end
    end
    return changed
end

local function look(entered)
    -- On the way out the game can already describe the world outside.
    local inInstance, kind = IsInInstance()
    if not inInstance or (kind ~= "party" and kind ~= "raid") or not insideRun() then return end
    local run = tick()
    if not run then return end
    local b = record(run)
    if b.left then b.left, b.entered, b.enteredPlayed = nil, clock(run), run.played end
    local map = GetInstanceInfo and ns.PlainNumber((select(8, GetInstanceInfo())))
    local changed = false
    if map and map > 0 and map ~= b.map then b.map, changed = map, true end
    local data = dataOf(b)
    local wing, byMap
    if data then wing, byMap = currentWing(data) end
    -- A wing with its own map has its own door too: the way back can't cross it.
    if b.hold ~= nil and (b.hold ~= b.wing or wing == b.hold or byMap) then b.hold = nil end
    if wing and not b.hold and wing ~= b.wing then b.wing, changed = wing, true end
    if checkLocks(run) then changed = true end
    if entered and RequestRaidInfo then RequestRaidInfo() end -- answers with UPDATE_INSTANCE_INFO
    if changed then ns:Fire("BOSS_CHANGED") end
end

ns:On("RUN_CHANGED", function(run)
    if not run or run.leftAt then unseen = nil end
    if not isInstanceRun(run) then return end
    if not run.leftAt then return look() end
    local b = record(run)
    local ghost = isGhost()
    if not ghost then b.left = true end
    -- A ghost runs back to the same instance. The ghost flag can come after the zone change, so
    -- still being dead counts too.
    if ghost or (UnitIsDead and isTrue(UnitIsDead("player"))) then
        b.hold = b.wing and hasKillIn(b, b.wing) and b.wing or nil
    else
        b.hold = nil
        -- Where only a kill can tell the wing, the next one may be another.
        local data = dataOf(b)
        if data and not data.areas then b.wing = nil end
    end
end)

-- A ghost outside keeps the list, and these can come after the zone change.
local function lifeChanged(raised)
    local run = ns.ready and ns.Session:ActiveRun()
    if not isInstanceRun(run) or not run.leftAt then return end
    -- Raised outside: a wing only a kill can tell is forgotten, as when leaving alive.
    if raised and not IsInInstance() and type(run.bosses) == "table" then
        local data = dataOf(run.bosses)
        if data and not data.areas then run.bosses.wing, run.bosses.hold = nil, nil end
    end
    ns:Fire("BOSS_CHANGED")
end
ns:RegisterEvent("PLAYER_ALIVE", function() lifeChanged(false) end) -- releasing the spirit
ns:RegisterEvent("PLAYER_UNGHOST", function() lifeChanged(true) end)

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function() look(true) end)
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "UPDATE_INSTANCE_INFO" }) do
    ns:RegisterEvent(event, function() look() end)
end

-- "Zul'Farrak has been reset.": the next visit is a new run. A run that was left ends where it was
-- left. If the message only comes in after the return, the run is split there. Without a leave to go
-- by, everything lives again and times count from here.
ns:RegisterEvent("CHAT_MSG_SYSTEM", function(_, text)
    text = plainText(text)
    if not text or not ns.ready or type(INSTANCE_RESET_SUCCESS) ~= "string" then return end
    -- A run that was stopped by hand: the next one is of another instance.
    local open = ns.Session:OpenInstance()
    if open and text == INSTANCE_RESET_SUCCESS:format(tostring(open.name)) then ns.Session:CloseOpenInstance() end
    local run = ns.Session:ActiveRun()
    if not isInstanceRun(run) or type(run.name) ~= "string" then return end
    if text ~= INSTANCE_RESET_SUCCESS:format(run.name) then return end
    -- Outside already, with the zoning still to be noticed: that comes first.
    if not IsInInstance() then ns.Session:CheckInstance() else ns.Session:Tick() end
    if run ~= ns.Session:ActiveRun() then return end -- out for too long: the run is over
    if run.leftAt then
        ns.Session:StopRun()
        ns.Session:CloseOpenInstance()
        return
    end
    local new = splitRun(run)
    local b = record(new)
    b.kills, b.hold = {}, nil
    if new == run then b.since = run.played else ns:Fire("RUN_CHANGED", new) end
    ns:Fire("BOSS_CHANGED")
end)

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------
local function rowOf(name, kill, rare)
    return { name = name, rare = rare == true, killed = kill ~= nil, at = kill and tonumber(kill.at) or nil }
end

-- Killed bosses that aren't in the data, by wing ("" for none), in the order they died.
local function unlisted(b, listed)
    local found = {}
    for key in pairs(type(b.kills) == "table" and b.kills or {}) do
        local kill = killOf(b, key)
        if kill and not listed[key] and type(kill.name) == "string" then found[#found + 1] = kill end
    end
    table.sort(found, function(x, y)
        local on, other = tonumber(x.on) or 0, tonumber(y.on) or 0
        if on ~= other then return on < other end
        return x.name < y.name
    end)
    return found
end

-- nil when there is nothing to show, otherwise
--   { groups = { { heading, rows = { { name, rare, killed, at } } } }, killed, total }
-- There is one group without a heading, or one per wing while the wing isn't known. Rares and
-- bosses that aren't in the data don't count; total is nil when there is no data at all.
function B:List(run)
    if not isInstanceRun(run) or type(run.bosses) ~= "table" then return nil end
    if run.leftAt and not isGhost() then return nil end -- outside, and not running back
    local b = run.bosses
    local data = dataOf(b)
    local side = UnitFactionGroup and UnitFactionGroup("player")
    local listed, wings, known = {}, {}, false
    for _, boss in ipairs(data and data.bosses or {}) do
        listed[keyOf(boss)] = true
        if boss.wing and wings[#wings] ~= boss.wing then wings[#wings + 1] = boss.wing end
        if boss.wing and boss.wing == b.wing then known = true end
    end
    local extra = unlisted(b, listed)
    if not data and #extra == 0 then return nil end

    local list = { groups = {}, killed = 0, total = data and 0 or nil }
    -- `wing`: only this wing's bosses; `rest`: also the unlisted ones that died before it was known.
    local function group(heading, wing, rest)
        local rows, rares = {}, {}
        for _, boss in ipairs(data and data.bosses or {}) do
            local kill = killOf(b, keyOf(boss))
            if boss.wing == wing and (kill or not boss.faction or boss.faction == side) then
                local into = boss.rare and rares or rows
                into[#into + 1] = rowOf(boss.name, kill, boss.rare)
                if not boss.rare then
                    list.total = list.total + 1
                    if kill then list.killed = list.killed + 1 end
                end
            end
        end
        for _, kill in ipairs(extra) do
            if kill.wing == wing or (rest and kill.wing == nil) then
                rows[#rows + 1] = rowOf(kill.name, kill)
                if not data then list.killed = list.killed + 1 end
            end
        end
        for _, row in ipairs(rares) do rows[#rows + 1] = row end
        if #rows > 0 then list.groups[#list.groups + 1] = { heading = heading, rows = rows } end
    end

    if known then
        group(nil, b.wing, true)
    elseif #wings > 0 then
        for _, wing in ipairs(wings) do group(wing, wing) end
        group("Other")
    else
        group()
    end
    return list
end
