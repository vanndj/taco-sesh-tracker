-- Taco Sesh Tracker: the Zones page of the history window's middle column, for one session or for all that a
-- range covers. Pure functions; nothing here changes a saved record.
local _, ns = ...
local P = {}
ns.HistoryZones = P

local Stats, Format, D, T, Z = ns.Stats, ns.Format, ns.HistoryData, ns.Totals, ns.Zones

-- What zones are ranked by on a tab: a counter and the time it was recorded in. The other tabs' stats
-- aren't kept by zone. Gold is ranked by farm value, also while the tab measures gold earned (see the tip), and at auction
-- prices only when it measures that.
local RANKED = {
    xp = { field = "xp", time = Z.Active, head = "XP" },
    gold = { field = "farm", time = function(rec) return rec.farmTime or 0 end, head = "Farm value",
        tip = { "Farm value", "Looted coin, quest gold, and looted items", "at vendor price. Gold from selling is left out: you", "sell in town, not where you earned it." } },
    auction = { field = "auction", time = function(rec) return rec.auctionTime or 0 end, head = "Farm value (auction)", tip = D.AUCTION_TIP },
}
local function rankedBy(q) return RANKED[D.Stat(q)] or RANKED[q.tab] end

-- What isn't a zone, in the order shown.
local ELSEWHERE = {
    { key = Z.RUNS, text = "Instance runs", tip = { "Dungeon, raid and battleground runs,", "trips outside included if you came back." } },
    { key = Z.TRAVEL, text = "Travel", tip = { "Flights, and zones crossed in under a", "minute without earning anything." } },
    { key = Z.INSTANCE, text = "Instance, no run", tip = { "Inside an instance without a dungeon, raid", "or battleground run: an arena, or while", "a run was paused or after it was stopped." } },
    { key = Z.UNKNOWN, text = "No known zone", tip = { "At sea, or the game didn't say where." } },
    { key = Z.REST, text = "Not recorded", tip = { "Not known by zone: from before zones were", "recorded, or loot priced after its run ended." } },
}

-- Whether zones are kept for a stat.
function P.Has(tab) return RANKED[tab] ~= nil end

-- XP by zone is over the sessions that earned any: time at the level cap would push a zone down.
local function counts(session, tab) return tab ~= "xp" or Stats.TotalXP(session.stats) > 0 end
local function dayCounts(day)
    for _, path in ipairs({ "xp.kill", "xp.quest", "xp.other" }) do
        if (tonumber(type(day.counts) == "table" and day.counts[path]) or 0) > 0 then return true end
    end
    return false
end

-- The sum for a view (HistoryFilter.View): its sessions, archived ones included, and `of`, how many of them
-- could have had zones. An archived day counts whole or not at all. Only the session being played
-- changes by itself, so the rest is kept with the view.
function P.OfView(v, tab)
    local key = tab == "xp" and "zones|xp" or "zones"
    local kept = v.cache[key]
    if not kept then
        kept = Z.NewSum()
        kept.of = 0
        for _, c in ipairs(v.chars) do T.ArchivedZones(kept, c.char, v.from, v.to, tab == "xp" and dayCounts or nil) end
        for _, day in ipairs(ns.HistoryFilter.ArchivedDays(v)) do
            if tab ~= "xp" or dayCounts(day) then kept.of = kept.of + (tonumber(day.sessions) or 0) end
        end
        for _, e in ipairs(v.sessions) do
            if not (v.live and e.record == v.live[1].record) and counts(e.record, tab) then
                Z.AddSession(kept, e.record)
                kept.of = kept.of + 1
            end
        end
        v.cache[key] = kept
    end
    local live = v.live and v.live[1].record
    if not (live and v.position[live] and counts(live, tab)) then return kept end
    local sum = Z.NewSum()
    Z.AddSum(sum, kept)
    Z.AddSession(sum, live)
    sum.of = kept.of + 1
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
local function list(rows, zones, q)
    local tab, by = q.tab, rankedBy(q)
    local function head(text, tip) rows[#rows + 1] = { head = true, text = text, tip = tip } end
    local function valueOf(rec)
        if by.time(rec) <= 0 and Z.Active(rec) > 0 then return nil end -- not recorded
        if q.perHour then return Stats.PerHour(rec[by.field] or 0, by.time(rec)) end
        return rec[by.field] or 0
    end
    local function row(name, rec, muted, tip)
        local v = valueOf(rec)
        local value = v and D.Full(tab, v) or by.time(rec) <= 0 and Z.Active(rec) > 0 and D.GREY .. "not recorded|r" or Format.NONE
        rows[#rows + 1] = { text = name, time = Format.Duration(rec.played or 0), value = value, muted = muted,
            tip = function() return details(name, rec, tip) end }
    end

    local ranked, short = {}, {}
    for key, rec in pairs(zones) do
        if type(key) == "number" then
            local enough = Z.Active(rec) >= D.SHORT
            local into = enough and ranked or short
            into[#into + 1] = { key = key, name = Z.Name(key), rec = rec, rate = enough and valueOf(rec) or -1 }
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

    head(by.head .. (q.perHour and " per hour" or "") .. " by zone", by.tip)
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
        if rec and (x.key ~= Z.REST or rec.played or rec.xp or rec.kills or rec.deaths or rec.gold or rec.farm
            or by.field == "auction" and rec.auction) then
            if not any then head("Elsewhere") end
            any = true
            row(x.text, rec, true, x.tip)
        end
    end
end

-- The page, as rows in the form of HistorySubject.Breakdown, for a session or a range of sessions (see
-- HistorySubject.Of), on a tab that has zones.
function P.Page(sub, q)
    local rows, range = {}, sub.kind == "range"
    local function none(text)
        rows[1], rows[2] = { head = true, text = "Zones" }, { note = true, tall = #text > 48, text = text }
        return rows
    end
    local word = range and "these sessions" or "this session"
    if q.tab == "xp" and Stats.TotalXP(sub.stats) == 0 then return none("No experience in " .. word .. ".") end
    local zones, sum
    if range then
        sum = P.OfView(sub.view, q.tab)
        zones = sum.sessions > 0 and sum.zones or nil
    else
        zones = Z.OfSession(sub.record)
    end
    if not zones then return none("Not recorded for " .. word .. ".") end
    list(rows, zones, q)
    if range then
        local notes = {}
        if sum.sessions < sum.of then
            notes[1] = "Recorded in " .. Format.Number(sum.sessions) .. " of " .. Format.Number(sum.of) .. " sessions" .. (q.tab == "xp" and " that earned XP." or ".")
        end
        if sum.of < sub.count then notes[#notes + 1] = "Only the sessions that earned XP are counted." end
        for i, text in ipairs(notes) do table.insert(rows, 1 + i, { note = true, tall = #text > 48, text = text }) end
    end
    return rows
end
