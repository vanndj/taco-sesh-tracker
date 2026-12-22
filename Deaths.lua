-- Taco Sesh Tracker: counts the player's own deaths.
-- Fires DEATH().
local _, ns = ...
local Deaths = ns:NewModule("Deaths")

Deaths.SAME = 2 -- seconds; a second report this soon is the same death

local lastAt       -- GetTime() of the last death counted
local wasDead      -- dead or a ghost at login: that death was counted before

local function isTrue(v) return not ns.Secret(v) and v == true end

function Deaths:OnLogin()
    lastAt = nil
    wasDead = (UnitIsDead and isTrue(UnitIsDead("player"))) or (UnitIsGhost and isTrue(UnitIsGhost("player"))) or false
end

ns:RegisterEvent("PLAYER_DEAD", function()
    if not ns.ready or wasDead then return end
    if UnitIsFeignDeath and isTrue(UnitIsFeignDeath("player")) then return end
    local now = GetTime()
    if lastAt and now - lastAt < Deaths.SAME then return end
    lastAt = now
    ns:Fire("DEATH")
end)

-- Releasing the spirit fires PLAYER_ALIVE too; either way the old death can't be reported again.
local function over() wasDead = false end
ns:RegisterEvent("PLAYER_ALIVE", over)
ns:RegisterEvent("PLAYER_UNGHOST", over)
