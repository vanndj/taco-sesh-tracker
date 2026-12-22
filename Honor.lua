-- Taco Sesh Tracker: honor, honorable kills, killing blows on players and PvP rank points.
-- Fires HONOR(amount), HONOR_KILL(count), KILLING_BLOW(count) and RANK_POINTS(amount), gains only.
--
-- Honor is a capped currency you can spend. The currency event is the only source, so chat
-- text (which may be secret) is never needed and nothing can count twice.
local _, ns = ...
local H = ns:NewModule("Honor")

H.CURRENCY = 1792
H.RANK_FACTION = 2800 -- the PvP rank track is a major faction; its points reset every season

H.BLOWS_STATISTIC = 1487 -- "Total Killing Blows", a lifetime count of players

local plain = ns.PlainNumber
local lastHonor, lastKills, lastBlows, lastRank -- last known values; nil until one was readable
local blowsAhead = 0 -- counted from a scoreboard before the statistic showed them

local function currencyInfo()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(H.CURRENCY)
    if type(info) ~= "table" then return nil end
    return plain(info.quantity), plain(info.maxQuantity)
end

-- Honor held and the most that can be held, or nil when either can't be read.
function H:Cap()
    local quantity, max = currencyInfo()
    if not quantity or not max or max <= 0 then return nil end
    return quantity, max
end

-- Honorable kills today; the client starts over at zero every day.
local function killsToday()
    if not GetPVPSessionStats then return nil end
    local kills = GetPVPSessionStats()
    return plain(kills)
end

-- Lifetime killing blows on players. Who landed a blow is hidden in battlegrounds, and so is the
-- scoreboard until the match is over, but this count is neither.
local function blowsTotal()
    if not GetAchievementCriteriaInfoByID then return nil end
    local ok, _, _, _, quantity = pcall(GetAchievementCriteriaInfoByID, H.BLOWS_STATISTIC, 0)
    return ok and plain(quantity) or nil
end

local function rankTotal()
    local api = C_MajorFactions
    if not (api and api.GetMajorFactionProgressionInfo and api.GetTotalReputationForRenownLevel) then return nil end
    local info = api.GetMajorFactionProgressionInfo(H.RANK_FACTION)
    if type(info) ~= "table" then return nil end
    local level, earned = plain(info.renownLevel), plain(info.renownReputationEarned)
    if not level or not earned then return nil end
    local base = plain(api.GetTotalReputationForRenownLevel(H.RANK_FACTION, level))
    return base and base + earned
end

-- Record what is held now without counting it.
function H:SetBaselines()
    lastHonor = currencyInfo() or lastHonor
    lastKills = killsToday() or lastKills
    lastBlows = blowsTotal() or lastBlows
    lastRank = rankTotal() or lastRank
end

function H:OnWorld()
    self:SetBaselines()
end

function H:OnCurrency(quantity, change)
    quantity, change = plain(quantity), plain(change)
    local last = lastHonor
    if quantity then
        lastHonor = quantity
        if quantity == last then return end -- already counted, or lost to the cap
        -- The balance is the better witness: a reported change can include honor lost to the
        -- cap, or be one of several gains the balance already shows. A fall says nothing.
        local rise = last and quantity - last
        if rise and (rise > 0 or not change) then change = rise end
    elseif change and last then
        lastHonor = last + change
    end
    if change and change > 0 then ns:Fire("HONOR", change) end
end

function H:OnKills()
    local kills = killsToday()
    if not kills then return end
    local last = lastKills
    lastKills = kills
    if not last then return end
    local gain = kills < last and kills or kills - last -- smaller: a new day started
    if gain > 0 then ns:Fire("HONOR_KILL", gain) end
end

function H:OnBlows()
    local total = blowsTotal()
    if not total then return end
    local last = lastBlows
    lastBlows = total
    local rise = last and total - last or 0
    if rise <= 0 then return end
    local gain = rise - blowsAhead
    blowsAhead = math.max(0, -gain)
    if last == 0 and rise > 1 then return end -- the statistic loading, not killing blows
    if gain > 0 then ns:Fire("KILLING_BLOW", gain) end
end

-- For when the statistic is missing, unreadable or still at zero: the finished match's scoreboard.
function H:OnScoreboard()
    self:OnBlows()
    if (blowsTotal() or 0) > 0 or not ns.Session:InBattleground() then return end
    local run = ns.Session:ActiveRun()
    local api = C_PvP
    if not run.matchDone or not (api and api.GetScoreInfoByPlayerGuid) then return end
    local info = api.GetScoreInfoByPlayerGuid(UnitGUID("player"))
    if ns.Secret(info) or type(info) ~= "table" then return end
    local missing = (plain(info.killingBlows) or 0) - (run.blowsBefore or 0) - run.stats.killingBlows
    if missing > 0 then
        blowsAhead = blowsAhead + missing
        ns:Fire("KILLING_BLOW", missing)
    end
end

function H:OnRank()
    local total = rankTotal()
    if not total then return end
    local last = lastRank
    lastRank = total
    if last and total > last then ns:Fire("RANK_POINTS", total - last) end -- lower: a new season
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function on(event, fn)
    ns:RegisterEvent(event, function(_, ...)
        if ns.inWorld then fn(...) end
    end)
end

on("CURRENCY_DISPLAY_UPDATE", function(id, quantity, change)
    if plain(id) == H.CURRENCY then H:OnCurrency(quantity, change) end
end)
on("PLAYER_PVP_KILLS_CHANGED", function() H:OnKills(); H:OnBlows() end)
on("PARTY_KILL", function() H:OnBlows() end)
on("CRITERIA_UPDATE", function() H:OnBlows() end)
on("PVP_MATCH_COMPLETE", function()
    -- The scoreboard is still hidden while this event runs, and its last update may lag.
    for _, delay in ipairs({ 1, 4 }) do C_Timer.After(delay, function() H:OnScoreboard() end) end
end)
on("UPDATE_FACTION", function() H:OnRank() end)
on("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", function() H:OnRank() end)
