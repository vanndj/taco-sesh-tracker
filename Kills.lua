-- Taco Sesh Tracker: counts mob kills by the player, their pets and their group. Enemy players
-- are killing blows instead (Honor.lua).
-- Fires KILL(targetGUID), or KILL(nil) when the client hides the target's GUID.
--
-- Source: the PARTY_KILL frame event (attackerGUID, targetGUID), added in 12.0. The combat log
-- events (COMBAT_LOG_EVENT_UNFILTERED / COMBAT_LOG_EVENT) are forbidden to addons since 12.0:
-- registering them raises ADDON_ACTION_FORBIDDEN, which pcall can't catch. Never register them.
local _, ns = ...
local K = ns:NewModule("Kills")

K.COUNTED_WINDOW = 60 -- a GUID counted this recently is never counted again

local counted = {} -- guid -> GetTime() it was counted

local groupCache -- the player's, the group's and their pets' GUIDs; rebuilt when they change

local function add(set, unit)
    local guid = UnitGUID(unit)
    if not ns.Secret(guid) and guid then set[guid] = true end
end

local function groupGUIDs()
    if groupCache then return groupCache end
    local set = {}
    add(set, "player")
    add(set, "pet")
    local prefix, count
    if IsInRaid and IsInRaid() then
        prefix, count = "raid", 40
    else
        prefix, count = "party", 4
    end
    for i = 1, count do
        add(set, prefix .. i)
        add(set, prefix .. "pet" .. i)
    end
    groupCache = set
    return set
end

local function resetGroup() groupCache = nil end
function K:OnLogin() groupCache = nil end
ns:RegisterEvent("GROUP_ROSTER_UPDATE", resetGroup)
ns:RegisterEvent("PLAYER_ENTERING_WORLD", resetGroup)
ns:RegisterEvent("UNIT_PET", resetGroup)

K.PRUNE_EVERY = 5
local lastPrune = 0

local function prune(now)
    if now - lastPrune < K.PRUNE_EVERY then return end
    lastPrune = now
    for guid, t in pairs(counted) do
        if now - t > K.COUNTED_WINDOW then counted[guid] = nil end
    end
end

function K:OnPartyKill(attackerGUID, targetGUID)
    local _, instanceType = IsInInstance()
    if ns.Secret(attackerGUID) then
        -- In instances both GUIDs are hidden, even for our own kills. A dungeon or raid holds
        -- nobody but the group, so the kill is ours; anywhere else it could be anyone's.
        if instanceType ~= "party" and instanceType ~= "raid" then return end
    elseif attackerGUID == nil or not groupGUIDs()[attackerGUID] then
        return
    end
    if ns.Secret(targetGUID) then
        if instanceType == "pvp" or instanceType == "arena" then return end -- may be a player
        ns:Fire("KILL", nil) -- can't de-duplicate, but PARTY_KILL fires once per death
        return
    end
    if type(targetGUID) ~= "string" or targetGUID == "" or targetGUID:find("^Player%-")
        or groupGUIDs()[targetGUID] then return end
    local now = GetTime()
    prune(now)
    if counted[targetGUID] then return end
    counted[targetGUID] = now
    ns:Fire("KILL", targetGUID)
end

ns:RegisterEvent("PARTY_KILL", function(_, attackerGUID, targetGUID)
    if not ns.ready then return end
    K:OnPartyKill(attackerGUID, targetGUID)
end)
