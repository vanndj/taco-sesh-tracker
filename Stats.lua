-- Taco Sesh Tracker: counter sets (one per session and per run) and rate math.
local _, ns = ...
local Stats = {}
ns.Stats = Stats

Stats.NOTABLE_CAP = 50
Stats.XP_SOURCES = { "kill", "quest", "other" }
Stats.GOLD_SOURCES = { "loot", "vendor", "quest", "mail", "other" }

-- Totals.lua adds up every number of a counter set over sessions, new counters included. Of these
-- it takes the largest instead.
Stats.MAXIMA = { jumpStreak = true }

local function base()
    return {
        xp = { kill = 0, quest = 0, other = 0 },
        gold = { loot = 0, vendor = 0, quest = 0, mail = 0, other = 0, spent = 0 },
        kills = 0,
        loot = { count = 0, notable = {} },
        honor = 0,      -- gained; spending never lowers it
        honorKills = 0,
        killingBlows = 0, -- on enemy players
        rankPoints = 0, -- PvP rank progress
        rep = {},       -- [factionID] = { name = "Argent Dawn", net = 900 }
        jumps = 0,
        jumpStreak = 0, -- the longest streak of jumps made within this record
    }
end

-- Counters added in 0.17.0. Older records have none of them, which means unknown, not zero: they
-- are never filled in, and nothing is added to one that is unknown.
function Stats.New()
    local set = base()
    set.deaths = 0
    set.lootValue = 0    -- looted items at vendor price
    set.gold.repairs = 0 -- the part of gold.spent that went to repairs
    -- Looted items at auction price. A record decides when it starts: without Auctionator then, it
    -- stays unknown; with it, items count at vendor price whenever there is no auction price,
    -- Auctionator being gone included.
    if ns.Auction and ns.Auction.Available() then set.auctionValue = 0 end
    return set
end

local function knownOnly(v) return type(v) == "number" and v or nil end

-- Fills any missing fields (saved data from an older or damaged file).
function Stats.Repair(set)
    if type(set) ~= "table" then
        local new = Stats.New()
        new.auctionValue = nil -- what a lost record looted is unknown
        return new
    end
    ns.CopyDefaults(set, base())
    set.deaths, set.lootValue = knownOnly(set.deaths), knownOnly(set.lootValue)
    set.gold.repairs = knownOnly(set.gold.repairs)
    set.auctionValue = knownOnly(set.auctionValue)
    for _, k in ipairs({ "honor", "honorKills", "killingBlows", "rankPoints", "jumps", "jumpStreak" }) do
        if type(set[k]) ~= "number" then set[k] = 0 end
    end
    set.jumps = math.max(0, math.floor(set.jumps))
    set.jumpStreak = math.min(math.max(0, math.floor(set.jumpStreak)), set.jumps)
    for id, e in pairs(set.rep) do
        if type(id) ~= "number" or type(e) ~= "table" or type(e.net) ~= "number" then
            set.rep[id] = nil
        elseif type(e.name) ~= "string" then
            e.name = "Faction " .. id
        end
    end
    return set
end

function Stats.Copy(set)
    local c = Stats.New()
    for k, v in pairs(set.xp) do c.xp[k] = v end
    for k, v in pairs(set.gold) do c.gold[k] = v end
    c.gold.repairs = set.gold.repairs
    c.deaths, c.lootValue = set.deaths, set.lootValue
    c.auctionValue = set.auctionValue
    c.kills = set.kills
    c.loot.count = set.loot.count
    for i = 1, #set.loot.notable do c.loot.notable[i] = set.loot.notable[i] end
    c.honor, c.honorKills, c.rankPoints = set.honor, set.honorKills, set.rankPoints
    c.killingBlows = set.killingBlows
    c.jumps, c.jumpStreak = set.jumps, set.jumpStreak
    for id, e in pairs(set.rep) do c.rep[id] = { name = e.name, net = e.net } end
    return c
end

function Stats.AddXP(set, source, n)
    n = tonumber(n) or 0
    if n <= 0 then return end
    if set.xp[source] == nil then source = "other" end
    set.xp[source] = set.xp[source] + n
end

function Stats.AddGold(set, source, n)
    n = tonumber(n) or 0
    if n <= 0 then return end
    if set.gold[source] == nil then source = "other" end
    set.gold[source] = set.gold[source] + n
end

-- The cost of a repair, which AddGold has already counted as spent.
function Stats.AddRepair(set, n)
    n = tonumber(n) or 0
    if n > 0 and set.gold.repairs then set.gold.repairs = set.gold.repairs + n end
end

function Stats.AddLootValue(set, n)
    n = tonumber(n) or 0
    if n > 0 and set.lootValue then set.lootValue = set.lootValue + n end
end

function Stats.AddAuctionValue(set, n)
    n = tonumber(n) or 0
    if n > 0 and set.auctionValue then set.auctionValue = set.auctionValue + n end
end

function Stats.AddDeath(set)
    if set.deaths then set.deaths = set.deaths + 1 end
end

function Stats.AddKill(set)
    set.kills = set.kills + 1
end

function Stats.AddLoot(set, link, qty, quality, notableQuality)
    qty = tonumber(qty) or 1
    set.loot.count = set.loot.count + qty
    if link and (tonumber(quality) or 0) >= (tonumber(notableQuality) or 2)
        and #set.loot.notable < Stats.NOTABLE_CAP then
        set.loot.notable[#set.loot.notable + 1] = link
    end
end

local function addGain(set, key, n)
    n = tonumber(n) or 0
    if n > 0 then set[key] = set[key] + n end
end

function Stats.AddHonor(set, n) addGain(set, "honor", n) end
function Stats.AddHonorKills(set, n) addGain(set, "honorKills", n) end
function Stats.AddKillingBlows(set, n) addGain(set, "killingBlows", n) end
function Stats.AddRankPoints(set, n) addGain(set, "rankPoints", n) end

-- Adds a jump. `streak` is the length of the streak it is part of; only the jumps made within
-- this record count towards the record's best.
function Stats.AddJump(set, streak)
    set.jumps = set.jumps + 1
    local n = math.min(tonumber(streak) or 1, set.jumps)
    if n > set.jumpStreak then set.jumpStreak = n end
end

-- Adds a reputation change; a negative delta is a loss.
function Stats.AddRep(set, id, name, delta)
    delta = tonumber(delta) or 0
    if not id or delta == 0 then return end
    local e = set.rep[id]
    if not e then
        e = { net = 0 }
        set.rep[id] = e
    end
    e.name = name or e.name or ("Faction " .. id)
    e.net = e.net + delta
end

-- { id, name, net } per faction, largest change first (gain or loss), ties by lower ID.
-- Factions that net to zero are left out. Never summed: one turn-in can pay several factions.
function Stats.RepList(set)
    local list = {}
    for id, e in pairs(set.rep) do
        if e.net ~= 0 then list[#list + 1] = { id = id, name = e.name, net = e.net } end
    end
    table.sort(list, function(a, b)
        local x, y = math.abs(a.net), math.abs(b.net)
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    return list
end

function Stats.TopRep(set)
    return Stats.RepList(set)[1]
end

function Stats.HasHonor(set)
    return set.honor > 0 or set.honorKills > 0 or set.killingBlows > 0
end

function Stats.TotalXP(set)
    return set.xp.kill + set.xp.quest + set.xp.other
end

function Stats.GoldGains(set)
    local g = set.gold
    return g.loot + g.vendor + g.quest + g.mail + g.other
end

-- Gold earned: coin looted, vendor sales and quest rewards. Every gold rate is over this; the net
-- is only ever shown as an amount.
function Stats.Earned(set)
    local g = set.gold
    return g.loot + g.vendor + g.quest
end

function Stats.NetGold(set)
    return Stats.GoldGains(set) - set.gold.spent
end

-- What farming brought in: coin, quest gold and looted items at vendor price. Items count when
-- they are looted, so gold from selling them is left out. Never add this to earned or net gold.
-- nil when the loot's value wasn't recorded.
function Stats.FarmValue(set)
    if not set.lootValue then return nil end
    return set.gold.loot + set.gold.quest + set.lootValue
end

-- The same with looted items at auction price (see Auction.lua). An estimate, before the auction
-- house cut. nil when it wasn't recorded.
function Stats.FarmValueAuction(set)
    if not set.auctionValue then return nil end
    return set.gold.loot + set.gold.quest + set.auctionValue
end

-- The battleground results among `runs`: how many of each (`unknown` counts closed ones without
-- a result, `old` the ones of them from before results were saved), and the honor of the whole
-- matches won and lost. A match split by a new session counts in one of them only.
function Stats.Matches(runs)
    local m = { win = 0, loss = 0, draw = 0, left = 0, unknown = 0, old = 0,
        winRuns = 0, winHonor = 0, lossRuns = 0, lossHonor = 0 }
    for _, run in ipairs(type(runs) == "table" and runs or {}) do
        if type(run) == "table" and run.kind == "battleground" then
            local result = run.result
            if result == "win" or result == "loss" or result == "draw" or result == "left" then
                m[result] = m[result] + 1
                if (result == "win" or result == "loss") and not run.partial then
                    local honor = type(run.stats) == "table" and tonumber(run.stats.honor) or 0
                    m[result .. "Runs"], m[result .. "Honor"] = m[result .. "Runs"] + 1, m[result .. "Honor"] + honor
                end
            elseif result ~= "split" and run.stop then
                m.unknown = m.unknown + 1
                if not run.scored then m.old = m.old + 1 end
            end
        end
    end
    m.played = m.win + m.loss + m.draw -- matches with a final result
    return m
end

-- Seconds a session or run was played without the time away: what every rate is based on. Records
-- from before away time was recorded have no `away`, and count in full.
function Stats.Active(record)
    local away = math.max(0, tonumber(record.away) or 0)
    return math.max(0, (tonumber(record.played) or 0) - away)
end

-- Amount per hour of active time (see Stats.Active); nil until there is a minute of it.
function Stats.PerHour(amount, active)
    active = tonumber(active) or 0
    if active < 60 then return nil end
    return (tonumber(amount) or 0) * 3600 / active
end
