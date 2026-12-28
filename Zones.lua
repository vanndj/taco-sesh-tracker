-- Taco Sesh Tracker: what a session earned in each zone. Here are the records, their saved form and
-- how to add them up; Session.lua decides when to count, HistoryZones.lua shows them.
--
-- session.zones = { [key] = record }. A key is the zone's map ID, which is the same in every language
-- (ns.db.zoneNames holds the names), or one of the places below that aren't a zone. A record has the
-- FIELDS that aren't zero. While the session is open it is a table; closed, a text with the numbers in the order
-- of FIELDS and without the zeros at the end: "3600 120 5400 130 2 5200 8100". A session without `zones` is from
-- before they were recorded. Older versions of the addon ignore all of this.
--
-- What a dungeon, raid or battleground run counts is never counted here too, so a session is the sum
-- of its zones and those runs (Z.OfSession).
local _, ns = ...
local Z = {}
ns.Zones = Z

local Stats = ns.Stats

-- gold: earned, as in the gold tab. farm: farm value; auction: the same at auction price.
-- farmTime and auctionTime: the active time in which those two were recorded, only in sums and the archive;
-- within one session it is all or nothing, as its own counters say.
Z.FIELDS = { "played", "away", "xp", "kills", "deaths", "gold", "farm", "auction", "farmTime", "auctionTime" }
Z.TRAVEL = "travel"     -- on a flight, or crossing a zone (see `crossed`)
Z.INSTANCE = "instance" -- inside an instance without a run of its own: an arena, a stopped, paused or manual run
Z.UNKNOWN = "unknown"   -- at sea, or the game didn't tell
Z.RUNS = "runs"         -- in sums: the dungeon, raid and battleground runs
Z.REST = "rest"         -- in sums: what is in the session, but not in its zones or runs
Z.CROSSED = 60          -- seconds; less than this without earning anything was only passing through

local SPECIAL = { travel = true, instance = true, unknown = true, runs = true, rest = true }
local ZONE = 3 -- Enum.UIMapType: 2 continent, 3 zone, 4 dungeon, 5 micro (a cave or a building)

local function tableOf(v) return type(v) == "table" and v or {} end

-- v when it is an ordinary amount; damaged data can hold anything.
local function amount(v)
    return type(v) == "number" and v >= 0 and v < 1e15 and v or nil
end

local function isKey(k)
    return SPECIAL[k] == true or (type(k) == "number" and k > 0 and k < 1e9 and k == math.floor(k))
end

---------------------------------------------------------------------------
-- Where the player is
---------------------------------------------------------------------------
local zoneOf = {} -- map ID -> the ID of its zone, false for a map that is in none
local here = {}   -- the zone last seen, and the game's name for where that was

-- The zone a map is in: itself, or the nearest one it is part of. A city is a zone. nil when it can't be told.
local function zoneOfMap(map)
    if zoneOf[map] ~= nil then return zoneOf[map] end
    if not C_Map.GetMapInfo then return nil end
    local at = map
    for _ = 1, 10 do
        local info = C_Map.GetMapInfo(at)
        if ns.Secret(info) or type(info) ~= "table" then return nil end
        local kind, parent = ns.PlainNumber(info.mapType), ns.PlainNumber(info.parentMapID)
        if not kind then return nil end
        if kind == ZONE then
            if not ns.Secret(info.name) and type(info.name) == "string" and info.name ~= "" then ns.db.zoneNames[at] = info.name end
            zoneOf[map] = at
            return at
        end
        if kind < ZONE or not parent or parent <= 0 then break end
        at = parent
    end
    zoneOf[map] = false
    return false
end

local function plainTrue(v) return not ns.Secret(v) and v and true or false end

-- The key of the place the player is in now.
function Z.Place()
    if IsInInstance and plainTrue((IsInInstance())) then return Z.INSTANCE end
    if UnitOnTaxi and plainTrue(UnitOnTaxi("player")) then return Z.TRAVEL end
    local map = C_Map and C_Map.GetBestMapForUnit and ns.PlainNumber(C_Map.GetBestMapForUnit("player"))
    local zone = map and zoneOfMap(map)
    local text = GetRealZoneText and GetRealZoneText()
    if ns.Secret(text) or text == "" then text = nil end
    if zone then
        here.zone, here.text = zone, text
        return zone
    end
    -- The map can be missing for a moment: it is still the same zone while the game calls it the same.
    if zone == nil and here.zone and text and text == here.text then return here.zone end
    return Z.UNKNOWN
end

function Z.Name(id)
    local name = tableOf(ns.db.zoneNames)[id]
    return type(name) == "string" and name or "Zone " .. tostring(id)
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
-- A saved record, open or closed, as a new table; nil when it is damaged.
local function read(v)
    local out = {}
    if type(v) == "string" then
        local i = 0
        for word in v:gmatch("%S+") do
            i = i + 1
            if Z.FIELDS[i] then
                local n = amount(tonumber(word))
                if not n then return nil end
                out[Z.FIELDS[i]] = n > 0 and n or nil
            end
        end
        if i == 0 then return nil end
    elseif type(v) == "table" then
        for _, field in ipairs(Z.FIELDS) do
            if v[field] ~= nil then
                local n = amount(v[field])
                if not n then return nil end
                out[field] = n > 0 and n or nil
            end
        end
    else
        return nil
    end
    return out
end

-- The closed form; nil for a record of nothing.
local function pack(rec)
    local parts, last = {}, 0
    for i, field in ipairs(Z.FIELDS) do
        local n = rec[field] or 0
        parts[i] = string.format("%.0f", n)
        if parts[i] ~= "0" then last = i end
    end
    return last > 0 and table.concat(parts, " ", 1, last) or nil
end

local function add(into, from)
    for _, field in ipairs(Z.FIELDS) do
        if from[field] then into[field] = (into[field] or 0) + from[field] end
    end
end

function Z.Active(rec) return math.max(0, (rec.played or 0) - (rec.away or 0)) end

-- A zone somebody only passed through, as on the way to another: that time goes to Z.TRAVEL.
local function crossed(key, rec)
    return type(key) == "number" and (rec.played or 0) < Z.CROSSED
        and not (rec.xp or rec.kills or rec.deaths or rec.gold or rec.farm or rec.auction)
end

-- Loot can get its price after its record was merged into another or its session was closed.
local WEAK = { __mode = "k" }
local movedTo = setmetatable({}, WEAK) -- record -> the one it was added to
local closedAs = setmetatable({}, WEAK) -- record -> { zones, key, auction }, where its closed form is

-- Adds to a counter of an open record, or of one that was open when `rec` was looked up. `rec` can be nil.
function Z.Add(rec, field, n)
    n = tonumber(n) or 0
    if not rec or n <= 0 then return end
    while movedTo[rec] do rec = movedTo[rec] end
    local closed = closedAs[rec]
    if closed and field == "auction" and not closed.auction then return end
    rec[field] = (rec[field] or 0) + n
    if closed then closed.zones[closed.key] = pack(rec) end
end

-- The open record of a place in `zones`, made when there is none.
function Z.Record(zones, key)
    local rec = zones[key]
    if type(rec) ~= "table" then
        rec = read(rec) or {}
        zones[key] = rec
    end
    return rec
end

-- Moves all open records of `from` into `zones`.
function Z.Merge(zones, from)
    for key, rec in pairs(from) do
        if type(rec) == "table" then
            if zones[key] == nil then
                zones[key] = rec
            else
                local into = Z.Record(zones, key)
                add(into, rec)
                movedTo[rec] = into
            end
        end
    end
end

-- Open zones as they come from the saved file: only what is whole. nil when nothing was recorded.
function Z.Repair(zones)
    if type(zones) ~= "table" then return nil end
    local out = {}
    for key, v in pairs(zones) do
        if isKey(key) then out[key] = read(v) end
    end
    return out
end

-- The closed form of a session's zones. `auction`: whether the session has an auction value.
function Z.Close(zones, auction)
    local out, open = {}, {}
    for key, v in pairs(zones) do
        if isKey(key) then open[key] = type(v) == "table" and v or read(v) end
    end
    local passed = {}
    for key, rec in pairs(open) do
        if crossed(key, rec) then passed[#passed + 1] = rec end
    end
    if #passed > 0 then
        open[Z.TRAVEL] = open[Z.TRAVEL] or {}
        for _, rec in ipairs(passed) do
            add(open[Z.TRAVEL], rec)
            rec.played, rec.away = nil, nil
        end
    end
    for key, rec in pairs(open) do
        rec.farmTime, rec.auctionTime = nil, nil
        if not auction then rec.auction = nil end
        out[key] = pack(rec)
        closedAs[rec] = { zones = out, key = key, auction = auction }
    end
    return out
end

---------------------------------------------------------------------------
-- Adding up
---------------------------------------------------------------------------
-- The record of a whole session or run.
function Z.Of(record)
    local stats = tableOf(record.stats)
    local gold, xp = tableOf(stats.gold), tableOf(stats.xp)
    local function n(v) return amount(v) or 0 end
    local out = { played = n(record.played), away = math.min(n(record.played), n(record.away)), kills = n(stats.kills), deaths = n(stats.deaths) }
    out.xp = n(xp.kill) + n(xp.quest) + n(xp.other)
    local coin = n(gold.loot) + n(gold.quest)
    out.gold = coin + n(gold.vendor)
    if amount(stats.lootValue) then out.farm, out.farmTime = coin + stats.lootValue, Z.Active(out) end
    if amount(stats.auctionValue) then out.auction, out.auctionTime = coin + stats.auctionValue, Z.Active(out) end
    return out
end

-- What is in `rec` beyond `less`; nil when that is nothing.
function Z.Beyond(rec, less)
    local out
    for _, field in ipairs(Z.FIELDS) do
        local n = (rec[field] or 0) - (less[field] or 0)
        if n > 0 then
            out = out or {}
            out[field] = n
        end
    end
    return out
end

-- Whether a run counts for itself, so that nothing of it is in a zone (while it is paused, nothing is of it).
function Z.HasOwnRun(run)
    return type(run) == "table" and (run.kind == "dungeon" or run.kind == "raid" or run.kind == "battleground")
end

-- A session by place, with its runs and the rest, which together are its totals: { [key] = record }.
-- nil when its zones weren't recorded.
function Z.OfSession(s)
    if type(s) ~= "table" or type(s.zones) ~= "table" then return nil end
    local whole, sum, out = Z.Of(s), {}, {}
    local function take(key, rec)
        add(sum, rec)
        if out[key] then add(out[key], rec) else out[key] = rec end
    end
    for key, v in pairs(s.zones) do
        local rec = isKey(key) and key ~= Z.RUNS and key ~= Z.REST and read(v)
        if rec and next(rec) then
            rec.farmTime, rec.auctionTime = nil, nil
            if whole.farmTime then rec.farmTime = Z.Active(rec) else rec.farm = nil end
            if whole.auctionTime then rec.auctionTime = Z.Active(rec) else rec.auction = nil end
            take(crossed(key, rec) and Z.TRAVEL or key, rec)
        end
    end
    for _, run in pairs(tableOf(s.runs)) do
        if Z.HasOwnRun(run) then take(Z.RUNS, Z.Of(run)) end
    end
    out[Z.REST] = Z.Beyond(whole, sum)
    return out
end

-- A sum over sessions: { sessions = how many had their zones recorded, zones = { [key] = record } }.
function Z.NewSum() return { sessions = 0, zones = {} } end

local function addAll(sum, zones)
    for key, rec in pairs(zones) do
        sum.zones[key] = sum.zones[key] or {}
        add(sum.zones[key], rec)
    end
end

function Z.AddSession(sum, s)
    local zones = Z.OfSession(s)
    if not zones then return end
    sum.sessions = sum.sessions + 1
    addAll(sum, zones)
end

function Z.AddSum(sum, other)
    sum.sessions = sum.sessions + other.sessions
    addAll(sum, other.zones)
end

---------------------------------------------------------------------------
-- The archive (see Totals.lua): archive.zones = { [day] = { sessions, zones = { [key] = closed form } } }.
-- Beside the days instead of in them, because older versions drop what they don't know in a day.
---------------------------------------------------------------------------
function Z.AddArchived(sum, day)
    if type(day) ~= "table" or type(day.zones) ~= "table" or not amount(day.sessions) then return end
    local zones = {}
    for key, v in pairs(day.zones) do
        if isKey(key) then zones[key] = read(v) end
    end
    Z.AddSum(sum, { sessions = day.sessions, zones = zones })
end

-- The archive's `day` with a session added, as a new table; nil when that has no zones.
function Z.Archived(day, s)
    local sum = Z.NewSum()
    Z.AddSession(sum, s)
    if sum.sessions == 0 then return nil end
    Z.AddArchived(sum, day)
    local out = { sessions = sum.sessions, zones = {} }
    for key, rec in pairs(sum.zones) do out.zones[key] = pack(rec) end
    return out
end
