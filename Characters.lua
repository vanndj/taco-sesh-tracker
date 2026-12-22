-- Taco Sesh Tracker: whose saved record is whose. Characters are told apart by GUID: a first name
-- can be shared, and there are no realms. A record holds its character's `guid`, `name` and
-- `surname`; its key in ns.db.characters is only a place to keep it:
--   the GUID, for a new record;
--   "Name-Realm", or "Name-" once the client had no realm to give, for an older one. Those keep their
--   key, so that an older version of the addon still finds them. That version goes by first name and
--   writes the GUID of whoever opens the record over `guid`, so `owner` holds it too and comes first.
local _, ns = ...
local C = ns:NewModule("Characters")

local function text(v)
    if ns.Secret(v) or type(v) ~= "string" then return nil end
    v = v:match("^%s*(.-)%s*$")
    return v ~= "" and v or nil
end

local function tableOf(v) return type(v) == "table" and v or {} end

local function playerGUID() return text(UnitGUID and UnitGUID("player")) end

-- The GUID of a record's character; nil when none was ever saved.
local function ownerOf(char) return text(char.owner) or char.guid end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------
-- The player's first name and surname; nil for what is hidden or hasn't loaded yet.
function C.ReadName()
    local function read(fn)
        if not fn then return nil end
        local first, surname = fn("player")
        first = text(first)
        if first == UNKNOWNOBJECT then return nil end
        return first, text(surname)
    end
    local first, surname = read(UnitNameUnmodified)
    if not first then first, surname = read(UnitName) end
    return first, surname
end

-- Half a name never replaces a whole one: after a rename, the surname may only come later.
local function saveName(char)
    local first, surname = C.ReadName()
    if not first or (not surname and text(char.surname)) then return end
    char.name, char.surname = first, surname
end

-- A record's first name: the saved one, or else the one in its old key. nil when neither is there.
local function firstName(key, char)
    if text(char.name) then return text(char.name) end
    if key == char.guid then return nil end
    return text(key:match("^[^%-]*"))
end

-- What to call a character: in full, or by first name until it has logged in since surnames are saved.
function C.Name(key, char)
    local first, surname = firstName(key, char), text(char.surname)
    if not first then return "Unknown name" end
    return surname and first .. " " .. surname or first
end

---------------------------------------------------------------------------
-- Reading old records. nil whenever something about one is damaged: then nothing is done with it.
---------------------------------------------------------------------------
local function timeOf(v) return ns.Totals.Time(v) end

-- Every session of a record, the open one first.
local function sessionsOf(char)
    if type(char.sessions) ~= "table" or (char.current ~= nil and type(char.current) ~= "table") then return nil end
    local list, n = { char.current }, 0
    for i in pairs(char.sessions) do
        if type(i) ~= "number" then return nil end
        n = n + 1
    end
    if n ~= #char.sessions then return nil end
    for _, s in ipairs(char.sessions) do list[#list + 1] = s end
    for _, s in ipairs(list) do
        if type(s) ~= "table" or not timeOf(s.start) or (s.stop ~= nil and not timeOf(s.stop)) then return nil end
    end
    return list
end

-- The highest level a record knows of: a level gained since the last login is in its newest session.
local function lastLevel(char)
    local newest = tableOf(char.current or tableOf(char.sessions)[1])
    local level, reached = tonumber(char.level), tonumber(newest.endLevel)
    return level and reached and math.max(level, reached) or level or reached
end

-- When the character was last known to play.
local function lastTime(char)
    local list, last = sessionsOf(char), timeOf(char.lastSeen)
    if not list or not last then return nil end
    for _, s in ipairs(list) do last = math.max(last, s.start, s.stop or 0) end
    return last
end

-- The oldest session of a record. nil when there may have been older ones: the archive has no levels.
local function firstSession(char)
    local archive, first = tableOf(char.archive), nil
    if next(tableOf(archive.days)) ~= nil or next(tableOf(archive.places)) ~= nil then return nil end
    for _, s in ipairs(sessionsOf(char) or {}) do
        if not first or s.start < first.start then first = s end
    end
    return first
end

local function levelCap()
    local cap = GetMaxPlayerLevel and ns.PlainNumber(GetMaxPlayerLevel())
    return cap and cap > 0 and cap or 60
end

-- The client used to give a realm name and then stopped, which started a second record for the same
-- character. Whether `char` is that second record, going on where `old` ends: at the same level, or
-- one above it, as when the session with that level in it was deleted since. Level 1 and the
-- level cap prove nothing: any new character starts at the one, and any two can be at the other.
local function continues(key, char, oldKey, old)
    local name = oldKey:match("^([^%-]+)%-.")
    if not name or key ~= name .. "-" or type(old.class) ~= "string" or old.class ~= char.class then return false end
    local first, last = firstSession(char), lastTime(old)
    local level, before = first and tonumber(first.startLevel), lastLevel(old)
    return last ~= nil and level ~= nil and before ~= nil and last < first.start and level > 1 and level < levelCap()
        and (level == before or level == before + 1)
end

---------------------------------------------------------------------------
-- Finding the player's record
---------------------------------------------------------------------------
local function records()
    local list = {}
    for key, char in pairs(ns.db.characters) do
        if type(key) == "string" and type(char) == "table" then list[#list + 1] = { key = key, char = char } end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

-- An older version of the addon makes a second record for a character that has one under its GUID:
-- the one under the GUID stays in use. Otherwise it is the one played last.
local function byGUID(list, guid)
    local best
    for _, r in ipairs(list) do
        local owner = ownerOf(r.char)
        if owner == guid or (r.key == guid and owner == nil) then
            if r.key == guid then return r end
            if not best or (timeOf(r.char.lastSeen) or 0) > (timeOf(best.char.lastSeen) or 0) then best = r end
        end
    end
    return best
end

-- The key 0.20.0 and older use for the player.
local function oldKeyOf(first)
    local realm = text(GetNormalizedRealmName and GetNormalizedRealmName()) or text(GetRealmName and GetRealmName()) or ""
    return (first or "Unknown") .. "-" .. realm:gsub("[%s%-]", "")
end

-- A record from before GUIDs were saved that can be the player's. With several, only the one an
-- older version would open: the others may be someone else's. So may one with a realm in its key when
-- another character has the record without: it can be the first part of that one's history, unless it
-- has a saved name, which those from before the split never do. One with a surname needs the same
-- surname: while the player's hasn't loaded, it is left alone.
local function adoptable(list, first, surname, class, level)
    local found, count = nil, 0
    for _, r in ipairs(first and class and level and list or {}) do
        local char = r.char
        local other = text(char.surname)
        if ownerOf(char) == nil and char.class == class and firstName(r.key, char) == first and (not other or surname == other)
            and lastLevel(char) and lastLevel(char) <= level then
            local later = tableOf(ns.db.characters[r.key:match("^[^%-]*") .. "-"])
            if text(char.name) or later == char or ownerOf(later) == nil or later.class ~= class then
                if r.key == oldKeyOf(first) then return r end
                found, count = r, count + 1
            end
        end
    end
    return count == 1 and found or nil
end

local function newRecord(guid, first)
    local base = guid or oldKeyOf(first)
    local key, n = base, 1
    while type(ns.db.characters[key]) == "table" do
        n = n + 1
        key = base .. " " .. n
    end
    local char = {}
    ns.db.characters[key] = char
    return { key = key, char = char }
end

---------------------------------------------------------------------------
-- Joining the two records of a split character
---------------------------------------------------------------------------
local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

-- The fields of `char` that change when `old`, the history before it, becomes part of it. Neither is touched.
local function joined(char, old)
    local sessions = {}
    for i, s in ipairs(char.sessions) do sessions[i] = s end
    if old.current then
        local open = copy(old.current)
        ns.Session:SealOld(open, old.lastSeen)
        sessions[#sessions + 1] = open
    end
    for _, s in ipairs(old.sessions) do sessions[#sessions + 1] = copy(s) end
    local new = { sessions = sessions, archive = copy(old.archive) }
    ns.Totals.Trim(new, ns.Session.HISTORY_CAP)
    if type(old.factions) == "table" then
        new.factions = copy(old.factions)
        for id, known in pairs(tableOf(char.factions)) do new.factions[id] = known end
    end
    for k, v in pairs(old) do
        if new[k] == nil and char[k] == nil and k ~= "current" and k ~= "lastSeen" then new[k] = copy(v) end
    end
    return new
end

-- Everything that could go wrong is done on copies; then the old record goes in one step.
local function join(key, char)
    local name = key:match("^([^%-]+)%-$")
    local old
    for _, r in ipairs(name and char.owner and records() or {}) do
        local c = r.char
        if r.key:match("^([^%-]+)%-.") == name and (ownerOf(c) == nil or ownerOf(c) == char.owner) and c.name == nil and (c.class == char.class or type(c.class) ~= "string") then
            if old then return end -- which one it was can't be told
            old = r
        end
    end
    if not old or not continues(key, char, old.key, old.char) then return end
    local done, new = pcall(joined, char, old.char)
    if not done then return end
    for k, v in pairs(new) do char[k] = v end
    ns.db.characters[old.key] = nil
end

---------------------------------------------------------------------------
-- Login
---------------------------------------------------------------------------
-- The player's record and its key, made when there is none.
function C:Open()
    local guid, list = playerGUID(), records()
    for _, r in ipairs(list) do -- everyone's, before an older version can write over another `guid`
        r.char.owner = text(r.char.owner) or text(r.char.guid)
        r.char.guid = r.char.owner or r.char.guid
    end
    local first, surname = C.ReadName()
    local _, class = UnitClass("player")
    local r = guid and byGUID(list, guid) or adoptable(list, first, surname, class, ns.PlainNumber(UnitLevel("player"))) or newRecord(guid, first)
    local char = r.char
    if type(char.sessions) ~= "table" then char.sessions = {} end
    if char.current ~= nil and type(char.current) ~= "table" then char.current = nil end
    char.owner = ownerOf(char) or guid
    char.guid = char.owner
    char.class = class
    saveName(char)
    join(r.key, char)
    char.level = UnitLevel("player")
    return r.key, char
end

-- What was still loading at login.
function C:OnWorld()
    saveName(ns.char)
    local guid = playerGUID()
    if guid and ns.char.owner == nil and not byGUID(records(), guid) then ns.char.owner, ns.char.guid = guid, guid end
end

ns:RegisterEvent("UNIT_NAME_UPDATE", function(_, unit)
    if ns.ready and (ns.Secret(unit) or unit == "player") then saveName(ns.char) end
end)
