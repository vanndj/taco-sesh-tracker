-- Taco Sesh Tracker: jumps. Each jump from the ground fires JUMP(streak), which Session adds to
-- the session and its active run; this module keeps the character's lifetime total and best
-- streak, saved by player GUID in ns.db.jumpers.
local _, ns = ...
local J = ns:NewModule("Jumps")

J.STREAK_WINDOW = 1.5 -- seconds allowed between jumps to keep a streak going

J.streak = 0
J.lastJump = nil

local function check(fn, ...)
    if type(fn) == "function" then return fn(...) end
    return false
end

-- Only real jumps from the ground count; pressing jump while falling, swimming, flying, riding
-- a taxi or sitting in a vehicle doesn't.
function J:CanCount()
    if check(IsFalling) then return false end
    if check(IsSwimming) then return false end
    if check(IsFlying) then return false end
    if check(UnitOnTaxi, "player") then return false end
    if check(UnitInVehicle, "player") then return false end
    return true
end

local function count(v)
    v = tonumber(v)
    return v and v >= 0 and v < math.huge and math.floor(v) or 0
end

local function validGUID(guid)
    return type(guid) == "string" and guid ~= "" and not ns.Secret(guid)
end

-- The lifetime record of the character with this GUID, made and repaired when `create` is set.
function J:Record(guid, create)
    local all = ns.db and ns.db.jumpers
    if not validGUID(guid) or type(all) ~= "table" then return nil end
    local rec = all[guid]
    if type(rec) ~= "table" then
        if not create then return nil end
        rec = {}
        all[guid] = rec
    end
    rec.jumps, rec.bestStreak = count(rec.jumps), count(rec.bestStreak)
    return rec
end

-- The player's lifetime record; nil while the GUID can't be read.
function J:Mine()
    return self:Record(ns.char and ns.char.guid)
end

-- A saved character's lifetime record (nil for one saved before its GUID was).
function J:ForCharacter(char)
    return type(char) == "table" and self:Record(char.guid) or nil
end

function J:CurrentStreak(now)
    if not self.lastJump then return 0 end
    if (now or GetTime()) - self.lastJump > self.STREAK_WINDOW then return 0 end
    return self.streak
end

function J:RecordJump(now)
    if self.lastJump and now - self.lastJump <= self.STREAK_WINDOW then
        self.streak = self.streak + 1
    else
        self.streak = 1
    end
    self.lastJump = now
    local rec = self:Mine()
    if rec then
        rec.jumps = rec.jumps + 1
        if self.streak > rec.bestStreak then rec.bestStreak = self.streak end
    end
    ns:Fire("JUMP", self.streak)
end

function J:OnJumpPressed()
    if not ns.ready or not self:CanCount() then return end
    self:RecordJump(GetTime())
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
function J:OnInit()
    -- Post-hook only: never replaces or taints the protected jump function.
    if type(JumpOrAscendStart) == "function" and type(hooksecurefunc) == "function" then
        hooksecurefunc("JumpOrAscendStart", function() J:OnJumpPressed() end)
    end
end

function J:OnLogin()
    self.streak, self.lastJump = 0, nil
    self:Record(ns.char.guid, true)
end
