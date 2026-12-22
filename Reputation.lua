-- Taco Sesh Tracker: reputation gains and losses per faction.
-- Fires REP(factionID, name, delta).
--
-- Standings are read by faction ID, never by walking the reputation list alone, because
-- factions under a collapsed header are missing from it. Headers are never expanded.
local _, ns = ...
local R = ns:NewModule("Reputation")

R.CHAT_WINDOW = 1 -- a first meeting and its chat line arrive within this many seconds

-- Factions with a standing in the client's faction data: Classic, then Forever.
R.KNOWN = {
    21, 47, 54, 59, 68, 69, 70, 72, 76, 81, 87, 92, 93, 169, 270, 349, 369, 470, 471, 509, 510, 529,
    530, 576, 577, 589, 609, 629, 630, 729, 730, 749, 789, 809, 889, 890, 891, 892, 909, 910,
    2586, 2587, 2641, 2719, 2740, 2747, 2758, 2765, 2778, 2779, 2782, 2787, 2798, 2799, 2819, 2826, 2827,
}
-- Internal factions, and 2800 (PvP rank points), which Honor.lua counts.
local SKIP = { [574] = true, [709] = true, [2800] = true, [2801] = true, [2802] = true, [2807] = true }

local standing = {} -- [id] = standing already counted
local meeting = {}  -- [id] = { name =, first =, chat = }: just met, waiting a moment for the chat line
local heard = {}    -- { name =, delta =, at = }: chat lines from the last moment

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------
local function usable(data)
    if type(data) ~= "table" then return nil end
    local id = ns.PlainNumber(data.factionID)
    if not id or SKIP[id] or ns.Secret(data.name) or type(data.name) ~= "string" then return nil end
    if not ns.PlainNumber(data.currentStanding) then return nil end
    if data.isHeader and not data.isHeaderWithRep then return nil end
    if C_Reputation.IsMajorFaction and C_Reputation.IsMajorFaction(id) then return nil end
    return data
end

local function read(id)
    if SKIP[id] or not (C_Reputation and C_Reputation.GetFactionDataByID) then return nil end
    return usable(C_Reputation.GetFactionDataByID(id))
end

-- Adds every faction visible in the reputation list to the remembered ones.
local function rememberVisible()
    local api = C_Reputation
    if not (api and api.GetNumFactions and api.GetFactionDataByIndex) then return end
    for i = 1, ns.PlainNumber(api.GetNumFactions()) or 0 do
        local data = usable(api.GetFactionDataByIndex(i))
        if data then ns.char.factions[data.factionID] = true end
    end
end

local function eachKnown(fn)
    rememberVisible()
    for _, id in ipairs(R.KNOWN) do fn(id) end
    for id in pairs(ns.char.factions) do fn(id) end
end

-- Record every standing as it is now without counting it.
function R:SetBaselines()
    local saved = ns.char.factions
    if type(saved) ~= "table" then
        saved = {}
        ns.char.factions = saved
    end
    for id in pairs(saved) do
        if type(id) ~= "number" then saved[id] = nil end
    end
    eachKnown(function(id)
        local data = read(id)
        if data then standing[id] = data.currentStanding end
    end)
end

function R:OnWorld()
    self:SetBaselines()
end

-- reaction (1-8), its label, progress into it, its size, and the next label (nil at the
-- highest standing). nil when the faction can't be read.
function R:Progress(id)
    local data = read(id)
    if not data then return nil end
    local reaction = ns.PlainNumber(data.reaction)
    local low, high = ns.PlainNumber(data.currentReactionThreshold), ns.PlainNumber(data.nextReactionThreshold)
    if not reaction or not low or not high then return nil end
    local label = _G["FACTION_STANDING_LABEL" .. reaction]
    if not label then return nil end
    local nextLabel = _G["FACTION_STANDING_LABEL" .. (reaction + 1)]
    return reaction, label, data.currentStanding - low, high - low, nextLabel
end

---------------------------------------------------------------------------
-- First meetings. With no earlier standing to compare, only the chat line has the amount.
---------------------------------------------------------------------------
local patterns

local function buildPatterns()
    patterns = {}
    local function add(fmt, sign)
        if type(fmt) == "string" and fmt ~= "" then
            -- No end anchor: a bonus note can follow the sentence.
            patterns[#patterns + 1] = { (ns.Loot.BuildPattern(fmt):gsub("%$$", "")), sign }
        end
    end
    add(FACTION_STANDING_INCREASED, 1)
    add(FACTION_STANDING_DECREASED, -1)
    add(FACTION_STANDING_INCREASED_ACCOUNT_WIDE, 1)
    add(FACTION_STANDING_DECREASED_ACCOUNT_WIDE, -1)
end

-- Faction name and signed amount of a reputation chat line, or nil.
function R:Parse(text)
    if not patterns then buildPatterns() end
    for i = 1, #patterns do
        local name, amount = text:match(patterns[i][1])
        if name and amount then
            if not tonumber(amount) then name, amount = amount, name end -- some languages put the amount first
            amount = tonumber(amount)
            if amount then return name, amount * patterns[i][2] end
        end
    end
end

local function pruneHeard(now)
    for i = #heard, 1, -1 do
        if now - heard[i].at > R.CHAT_WINDOW then table.remove(heard, i) end
    end
end

-- Counts a first meeting once, when its moment is over: the chat lines if there were any,
-- otherwise whatever changed since the faction was first seen.
local function finishMeeting(id)
    local m = meeting[id]
    if not m then return end
    meeting[id] = nil
    local data = read(id)
    local now = data and data.currentStanding or m.first + m.chat
    standing[id] = now
    local delta = m.chat ~= 0 and m.chat or now - m.first
    if delta ~= 0 then ns:Fire("REP", id, m.name, delta) end
end

function R:OnBeforeLogout()
    local open = {}
    for id in pairs(meeting) do open[#open + 1] = id end
    for _, id in ipairs(open) do finishMeeting(id) end
end

local function firstMeeting(data)
    local id = data.factionID
    local m = { name = data.name, first = data.currentStanding, chat = 0 }
    meeting[id] = m
    pruneHeard(GetTime())
    for i = #heard, 1, -1 do
        if heard[i].name == m.name then
            m.chat = m.chat + heard[i].delta
            table.remove(heard, i)
        end
    end
    C_Timer.After(R.CHAT_WINDOW, function() finishMeeting(id) end)
end

function R:OnChat(text)
    if ns.Secret(text) or type(text) ~= "string" then return end
    local name, delta = self:Parse(text)
    if not name then return end
    for _, m in pairs(meeting) do
        if m.name == name then
            m.chat = m.chat + delta
            return
        end
    end
    local now = GetTime()
    pruneHeard(now)
    heard[#heard + 1] = { name = name, delta = delta, at = now }
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------
-- Both reputation events end up here and share one baseline, so whichever comes second
-- finds nothing left to count.
function R:Check(id)
    if meeting[id] then return end
    local data = read(id)
    if not data then return end
    local last, now = standing[id], data.currentStanding
    if last == nil then
        firstMeeting(data)
    elseif now ~= last then
        standing[id] = now
        ns:Fire("REP", id, data.name, now - last)
    end
end

local function on(event, fn)
    ns:RegisterEvent(event, function(_, ...)
        if ns.inWorld then fn(...) end
    end)
end

on("FACTION_STANDING_CHANGED", function(id)
    id = ns.PlainNumber(id)
    if not id or SKIP[id] then return end
    ns.char.factions[id] = true
    R:Check(id)
end)
on("UPDATE_FACTION", function() eachKnown(function(id) R:Check(id) end) end)
on("CHAT_MSG_COMBAT_FACTION_CHANGE", function(text) R:OnChat(text) end)
