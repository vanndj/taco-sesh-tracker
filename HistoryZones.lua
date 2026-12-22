-- Taco Sesh Tracker: the two zone pages of the history window's middle column: the zones of one session, and
-- those of everything the filter covers. Pure functions; nothing here changes a saved record.
local _, ns = ...
local P = {}
ns.HistoryZones = P

local Stats, Format, D, T, Z = ns.Stats, ns.Format, ns.HistoryData, ns.Totals, ns.Zones

-- What zones are ranked by on a tab: a counter and the time it was recorded in. The other tabs' stats
-- aren't kept by zone.
local RANKED = {
    xp = { field = "xp", time = Z.Active, head = "XP per hour by zone" },
    gold = { field = "farm", time = function(rec) return rec.farmTime or 0 end, head = "Farm value per hour by zone" },
}

-- What isn't a zone, in the order shown.
local ELSEWHERE = {
    { key = Z.RUNS, text = "Instance runs", tip = { "Dungeon, raid and battleground runs,", "trips outside included if you came back." } },
    { key = Z.TRAVEL, text = "Travel", tip = { "Flights, and zones crossed in under a", "minute without earning anything." } },
    { key = Z.INSTANCE, text = "Instance, no run", tip = { "Inside an instance without a dungeon, raid", "or battleground run, such as an arena." } },
    { key = Z.UNKNOWN, text = "No known zone", tip = { "At sea, or the game didn't say where." } },
    { key = Z.REST, text = "Not recorded", tip = { "Not known by zone: from before zones were", "recorded, or loot priced after its run ended." } },
}

-- The sum for a view (HistoryFilter.View): its sessions, archived ones included. Only the session being
-- played changes by itself, so the rest is kept with the view.
function P.OfView(v)
    local kept = v.cache.zones
    if not kept then
        kept = Z.NewSum()
        for _, c in ipairs(v.chars) do T.ArchivedZones(kept, c.char, v.from, v.to) end
        for _, e in ipairs(v.sessions) do
            if not e.current then Z.AddSession(kept, e.record) end
        end
        v.cache.zones = kept
    end
    local live = v.live and v.live[1].record
    if not (live and v.position[live]) then return kept end
    local sum = Z.NewSum()
    Z.AddSum(sum, kept)
    Z.AddSession(sum, live)
    return sum
end

-- Everything known about one place, for its tooltip.
local function details(name, rec, tip)
    local active = Z.Active(rec)
    local lines = { name, "Played " .. Format.Played({ played = rec.played or 0, away = rec.away or 0 }) }
    local function line(text, key, n, time)
        local rate = Stats.PerHour(n, time)
        lines[#lines + 1] = text .. ": " .. D.Full(key, n) .. (n > 0 and rate and ", " .. D.Full(key, rate) .. "/hr" or "")
    end
    local function value(text, n, time)
        if time <= 0 and active > 0 then
            lines[#lines + 1] = text .. ": not recorded"
            return
        end
        line(text, "gold", n or 0, time)
        if time < active then lines[#lines + 1] = "  recorded for " .. Format.Duration(time) .. " of it" end
    end
    line("Experience", "xp", rec.xp or 0, active)
    line("Gold earned", "gold", rec.gold or 0, active)
    value("Farm value", rec.farm, rec.farmTime or 0)
    if ns.db.settings.showAuctionValue and (rec.auctionTime or 0) > 0 then value("Farm value (auction)", rec.auction, rec.auctionTime) end
    line("Mobs killed", "xp", rec.kills or 0, active)
    line("Deaths", "xp", rec.deaths or 0, active)
    for _, text in ipairs(tip or {}) do lines[#lines + 1] = text end
    return lines
end

-- Adds the rows of a sum's places, in the form of HistoryData.Breakdown; `time` is what was played there.
local function list(rows, zones, tab)
    local by = RANKED[tab]
    local function head(text) rows[#rows + 1] = { head = true, text = text } end
    local function rateOf(rec) return by and Stats.PerHour(rec[by.field] or 0, by.time(rec)) end
    local function row(name, rec, muted, tip)
        local value
        if by then
            local rate = rateOf(rec)
            value = rate and D.Full(tab, rate) or by.time(rec) <= 0 and Z.Active(rec) > 0 and D.GREY .. "not recorded|r" or Format.NONE
        end
        rows[#rows + 1] = { text = name, time = Format.Duration(rec.played or 0), value = value, muted = muted,
            tip = function() return details(name, rec, tip) end }
    end

    local ranked, short = {}, {}
    for key, rec in pairs(zones) do
        if type(key) == "number" then
            local enough = Z.Active(rec) >= D.SHORT
            local into = enough and ranked or short
            into[#into + 1] = { key = key, name = Z.Name(key), rec = rec, rate = enough and rateOf(rec) or -1 }
        end
    end
    local function before(a, b)
        if a.rate ~= b.rate then return a.rate > b.rate end
        local x, y = a.rec.played or 0, b.rec.played or 0
        if x ~= y then return x > y end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end
    table.sort(ranked, before)
    table.sort(short, before)

    head(by and by.head or "Time by zone")
    if not by then rows[#rows + 1] = { note = true, tall = true, text = "Rates by zone are on the Experience and Gold earned tabs." } end
    for _, x in ipairs(ranked) do row(x.name, x.rec) end
    if #ranked == 0 then rows[#rows + 1] = { note = true, text = "No zone with 10 active minutes yet." } end
    if #short > 0 then
        head("Under 10 active minutes")
        for _, x in ipairs(short) do row(x.name, x.rec, true, { "Too short to rank." }) end
    end
    local any = false
    for _, x in ipairs(ELSEWHERE) do
        local rec = zones[x.key]
        -- The rest can be nothing but the time or an auction value that a run didn't record.
        if rec and (x.key ~= Z.REST or rec.played or rec.xp or rec.kills or rec.deaths or rec.gold or rec.farm) then
            if not any then head("Elsewhere") end
            any = true
            row(x.text, rec, true, x.tip)
        end
    end
end

-- The zones of a session.
function P.SessionPage(e, q)
    local zones = Z.OfSession(e.record)
    if not zones then
        return { { head = true, text = "Zones" }, { note = true, text = "Not recorded for this session." } }
    end
    local rows = {}
    list(rows, zones, q.tab)
    return rows
end

-- The zones of a view; `total` is from HistoryFilter.Totals.
function P.TotalsPage(v, total, q)
    local sum = P.OfView(v)
    local rows = { { head = true, text = ns.HistoryFilter.RangeText(v.filter),
        value = Format.Number(total.sessions) .. (total.sessions == 1 and " session" or " sessions") } }
    if sum.sessions == 0 then
        rows[2] = { note = true, text = "Zones not recorded." }
        return rows
    end
    if sum.sessions < total.sessions then
        rows[2] = { note = true, text = "Zones recorded in " .. Format.Number(sum.sessions) .. " of them." }
    end
    list(rows, sum.zones, q.tab)
    return rows
end
