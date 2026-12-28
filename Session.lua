-- Taco Sesh Tracker: sessions and runs, played time, and routing of GOLD/XP/KILL/LOOT
-- into the counter sets of the current session and its active run.
local _, ns = ...
local S = ns:NewModule("Session")
local Stats, Zones = ns.Stats, ns.Zones

S.RELOG = 1800        -- a login within this long after lastSeen continues the session
S.GRACE = 600         -- an automatic run survives this long outside its instance
S.BG_SETTLE = 5       -- rewards this soon after leaving a battleground still belong to its run
S.HEARTBEAT = 60
S.HISTORY_CAP = 200

local function clamp(n) return math.max(0, n or 0) end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
local function newSession(now)
    local level = UnitLevel("player") or 0
    return {
        start = now, stop = nil, played = 0, away = 0,
        startLevel = level, endLevel = level,
        stats = Stats.New(),
        zones = {}, -- see Zones.lua
        runs = {},
        activeRun = nil,
    }
end

local function repairRun(run)
    run.played = tonumber(run.played) or 0
    run.away, run.awayAtLeave = tonumber(run.away), tonumber(run.awayAtLeave)
    run.matchStart = tonumber(run.matchStart)
    run.start, run.stop = tonumber(run.start), tonumber(run.stop)
    run.leftAt, run.playedAtLeave = tonumber(run.leftAt), tonumber(run.playedAtLeave)
    run.blowsBefore = tonumber(run.blowsBefore)
    if type(run.name) ~= "string" then run.name = "Run" end
    run.paused = (S.CanPause(run) and run.paused == true) or nil
    run.wasPaused, run.wasPausedAtLeave = (run.paused or run.wasPaused == true) or nil, run.wasPausedAtLeave == true or nil
    run.pausedFor, run.pausedForAtLeave = tonumber(run.pausedFor), tonumber(run.pausedForAtLeave)
    if run.openInstance ~= "inside" and run.openInstance ~= "left" then run.openInstance = nil end
    run.openLeft = run.openInstance and tonumber(run.openLeft)
    run.stats = Stats.Repair(run.stats)
    if run.statsAtLeave ~= nil then run.statsAtLeave = Stats.Repair(run.statsAtLeave) end
    run.outside = type(run.outside) == "table" and { at = tonumber(run.outside.at), zones = Zones.Repair(run.outside.zones) or {} } or nil
    local v = run.visit
    if type(v) == "table" and type(v.before) == "table" and tonumber(v.start) and tonumber(v.played) then
        for _, k in ipairs({ "start", "played", "away", "earlier", "pausedFor" }) do v[k] = tonumber(v[k]) end
        for _, k in ipairs({ "at", "played", "away", "pausedFor" }) do v.before[k] = tonumber(v.before[k]) end
        v.wasPaused, v.before.wasPaused = v.wasPaused == true or nil, v.before.wasPaused == true or nil
        v.stats, v.before.stats = Stats.Repair(v.stats), Stats.Repair(v.before.stats)
        v.outside = Zones.Repair(v.outside)
    else
        run.visit = nil
    end
    return run
end

-- Keeps the runs that are records, in order, with `activeRun` still on the same one.
local function repairRuns(s)
    local runs, keys = type(s.runs) == "table" and s.runs or {}, {}
    for k, run in pairs(runs) do
        if type(k) == "number" and type(run) == "table" then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local kept, active = {}, nil
    for i, k in ipairs(keys) do
        kept[i] = repairRun(runs[k])
        if k == s.activeRun then active = i end
    end
    for i, run in ipairs(kept) do
        if i ~= active then run.paused = nil end
    end
    s.runs, s.activeRun = kept, active
end

local function repairSession(s)
    s.played = tonumber(s.played) or 0
    s.away = tonumber(s.away) -- stays nil when it wasn't recorded
    s.start = tonumber(s.start) or ns.Now()
    s.stats = Stats.Repair(s.stats)
    s.zones = Zones.Repair(s.zones) -- stays nil when none were recorded
    repairRuns(s)
    return s
end

-- Closed records and other characters are only ever read, so fill in their counters once here.
function S:OnInit()
    for _, char in pairs(ns.db.characters) do
        if type(char) == "table" then
            local list = { type(char.current) == "table" and char.current or nil }
            for _, s in pairs(type(char.sessions) == "table" and char.sessions or {}) do list[#list + 1] = s end
            for _, s in ipairs(list) do
                if type(s) == "table" then
                    s.stats = Stats.Repair(s.stats)
                    for _, run in pairs(type(s.runs) == "table" and s.runs or {}) do
                        if type(run) == "table" then run.stats = Stats.Repair(run.stats) end
                    end
                end
            end
        end
    end
end

-- Whether a run of this kind can be paused. A battleground can't: a match goes on without you.
function S.CanPause(run)
    return run ~= nil and (run.kind == "manual" or run.kind == "dungeon" or run.kind == "raid")
end

function S:Current()
    return ns.char and ns.char.current
end

function S:ActiveRun()
    local s = self:Current()
    return s and s.activeRun and s.runs[s.activeRun] or nil
end

---------------------------------------------------------------------------
-- Zones. What happens in a zone counts for it, unless a dungeon, raid or battleground run counts it. A
-- paused run counts nothing, so that is the zone's (Zones.INSTANCE inside the instance). While
-- such a run waits outside for the player to come back, that isn't known yet: until then it is
-- kept apart in run.outside = { at = its leftAt, zones }. When the player comes back the run has it.
---------------------------------------------------------------------------
-- What was kept apart since the run was left. An older version of the addon leaves an earlier trip's behind.
local function outsideOf(run)
    local o = run.leftAt and run.outside
    return type(o) == "table" and o.at == run.leftAt and type(o.zones) == "table" and o.zones or nil
end

-- The record of the place the player is in, in the open session; nil while a run has it all.
function S:ZoneRecord()
    local s = self:Current()
    if not ns.ready or not s then return nil end
    local run, zones = self:ActiveRun(), nil
    if Zones.HasOwnRun(run) and not run.paused then
        if not run.leftAt then return nil end
        zones = outsideOf(run)
        if not zones then
            zones = {}
            run.outside = { at = run.leftAt, zones = zones }
        end
    else
        if type(s.zones) ~= "table" then s.zones = {} end
        zones = s.zones
    end
    return Zones.Record(zones, self.place or Zones.UNKNOWN)
end

-- What was kept apart turned out to be the session's own.
local function toSession(s, zones)
    if not zones or next(zones) == nil then return end
    if type(s.zones) ~= "table" then s.zones = {} end
    Zones.Merge(s.zones, zones)
end

---------------------------------------------------------------------------
-- Played time. `played` is all the time in game, and the clock boss kills go by. `away` is how much
-- of it the player was marked away (AFK); rates leave that out (Stats.Active).
---------------------------------------------------------------------------
-- The game's away flag; nil while it is hidden (secret) or can't be read.
local function awayFlag()
    if not UnitIsAFK then return nil end
    local flag = UnitIsAFK("player")
    if ns.Secret(flag) then return nil end
    return flag and true or false
end

-- `away` is nil in a record from before it was recorded, until there is some.
local function addTime(record, elapsed, away)
    record.played = record.played + elapsed
    if away and elapsed > 0 then record.away = (record.away or 0) + elapsed end
end

-- Heartbeat body: adds the time since the last tick to the session and active run, as away or not
-- by what was known until now, and then reads the flag again. A hidden flag changes nothing.
function S:Tick()
    local s = self:Current()
    if not s then return end
    local now = ns.Now()
    self:Look(now)
    local run = self:ActiveRun()
    local flag = awayFlag()
    if flag ~= nil then self.away = flag end
    ns.char.lastSeen = now
    if run and self.UpdateMatch then self:UpdateMatch(run, now) end
    if self.CheckRunTimeout then self:CheckRunTimeout(now) end
end

-- Adds the time since the last look to the session, the active run and the zone the player was in, and
-- looks where they are now. All a tick does to the played time; it can also come between two ticks.
function S:Look(now)
    local s, run = self:Current(), self:ActiveRun()
    if not s then return end
    local elapsed = clamp(now - (self.lastTick or now))
    self.lastTick = now
    addTime(s, elapsed, self.away)
    if run and run.paused then
        run.pausedFor = (run.pausedFor or 0) + elapsed
    elseif run then
        addTime(run, elapsed, self.away)
    end
    if elapsed > 0 then
        local zone = self:ZoneRecord()
        Zones.Add(zone, "played", elapsed)
        if self.away then Zones.Add(zone, "away", elapsed) end
    end
    self.place = Zones.Place()
end

-- Whether the player is away now, as far as is known.
function S:IsAway()
    return self.away == true
end

ns:RegisterEvent("PLAYER_FLAGS_CHANGED", function(_, unit)
    if ns.ready and (ns.Secret(unit) or unit == "player") then S:Tick() end
end)

-- Other signs of being away or back. They only count while the flag itself is hidden, so that nobody
-- stays away for a whole dungeon after coming back.
local function noticed(away)
    if not ns.ready or S.away == away or awayFlag() ~= nil then return end
    S:Tick()
    S.away = away
end
local function back() noticed(false) end

ns:RegisterEvent("PLAYER_STARTED_MOVING", back)
ns:RegisterEvent("UNIT_SPELLCAST_SENT", back) -- the player's own casts only
ns:On("JUMP", back)

-- "You are now Away." or "You are now Away: %s", up to the player's own text.
local function isMarkedAway(msg)
    if msg == MARKED_AFK then return true end
    local start = type(MARKED_AFK_MESSAGE) == "string" and MARKED_AFK_MESSAGE:match("^[^%%]+")
    return start ~= nil and start ~= false and msg:sub(1, #start) == start
end
ns:RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
    if ns.Secret(msg) or type(msg) ~= "string" then return end
    if msg == CLEARED_AFK then back() elseif isMarkedAway(msg) then noticed(true) end
end)

---------------------------------------------------------------------------
-- Session lifecycle
---------------------------------------------------------------------------
function S:StartSession(now)
    local s = newSession(now or ns.Now())
    ns.char.current = s
    self.lastTick = s.start
    ns:Fire("SESSION_CHANGED", s)
    return s
end

-- No later run took over the match this one was stopped in by hand.
local function endOpenMatch(run)
    if not run.openMatch then return end
    run.openMatch = nil
    if run.result == "split" then run.result = "left" end
end

-- The dungeon or raid run that was stopped by hand, in this session or an earlier one, while its instance
-- may still be the same: `openInstance` is "inside" until the player has been out of it, then "left" (at
-- `openLeft`). A ghost running back hasn't been out.
local function openIn(session)
    local list = type(session) == "table" and type(session.runs) == "table" and session.runs or {}
    for i = #list, 1, -1 do
        if type(list[i]) == "table" and list[i].openInstance then return list[i] end
    end
end
function S:OpenInstance()
    local open = openIn(self:Current())
    for _, session in ipairs(ns.char.sessions) do
        open = open or openIn(session)
    end
    return open
end

function S:CloseOpenInstance()
    local open = self:OpenInstance()
    if open then open.openInstance, open.openLeft = nil, nil end
end

-- The ghost flag can come after the zone change, so still being dead counts too.
local function isGhost()
    for _, is in ipairs({ UnitIsGhost or false, UnitIsDead or false }) do
        local yes = is and is("player")
        if not ns.Secret(yes) and yes then return true end
    end
    return false
end

local function leaveOpen()
    local open = not isGhost() and S:OpenInstance()
    if open and open.openInstance == "inside" then open.openInstance, open.openLeft = "left", ns.Now() end
end

local function seal(session, stopTime)
    stopTime = math.max(session.start or 0, stopTime)
    if session.activeRun then S:CloseRunOf(session, stopTime) end
    session.activeRun, session.stop = nil, stopTime
    if type(session.zones) == "table" then session.zones = Zones.Close(session.zones, session.stats.auctionValue ~= nil) end
end

-- Closes a session left open by another saved record, last seen at `lastSeen`, without moving it.
function S:SealOld(session, lastSeen)
    repairSession(session)
    local run = session.activeRun and session.runs[session.activeRun]
    if run and run.kind == "battleground" then self:LeftMatch(run) end
    seal(session, lastSeen)
    for _, r in ipairs(session.runs) do
        endOpenMatch(r)
        r.openInstance, r.openLeft = nil, nil
    end
end

-- Closes `session` at `stopTime`, closing its active run too, and moves it into history.
-- The oldest session beyond the cap goes to the archive (Totals.lua).
function S:Close(session, stopTime)
    seal(session, stopTime or ns.Now())
    self.settling = nil
    local char = ns.char
    if char.current == session then char.current = nil end
    table.insert(char.sessions, 1, session)
    ns.Totals.Trim(char, S.HISTORY_CAP)
    ns:Fire("SESSION_CHANGED", nil)
end

-- Inside an instance the new session gets its own run at once, unless the player stopped theirs there.
-- A pause goes on in it, and one that was ever paused leaves its mark.
function S:NewSession()
    local s = self:Current()
    local old, paused
    if s then
        self:Tick()
        old = self:ActiveRun()
        if old and old.leftAt then old = nil end -- not the instance the player is in
        paused = old and old.paused
        self:Close(s, ns.Now())
    end
    local new = self:StartSession(ns.Now())
    self:CheckInstance()
    local run = self:ActiveRun()
    if old and run and run.kind == old.kind and run.name == old.name then
        self:CarryOver(old, run)
        if S.CanPause(run) then run.paused, run.wasPaused = paused, old.wasPaused end
        if run.paused then ns:Fire("RUN_CHANGED", run) end
    end
    return new
end

-- What `run` needs to know of `old`, the run of the same instance or match that was just closed.
function S:CarryOver(old, run)
    if run.kind == "battleground" then
        -- A match counts once: for the run it ended in.
        run.partial = true
        if old.matchDone then run.result = "split" end
        old.openMatch = nil
        run.matchStart = run.matchStart or old.matchStart
        run.matchDone = run.matchDone or old.matchDone
        -- The scoreboard counts the whole match.
        run.blowsBefore = (old.blowsBefore or 0) + old.stats.killingBlows
    else
        run.partial = run.partial or old.partial -- joined midway, as `old` was
        if ns.Bosses then ns.Bosses:CarryOver(old, run) end
    end
end

function S:OnLogin()
    local char = ns.char
    local now = ns.Now()
    local s = char.current
    self.away, self.place = awayFlag() or false, Zones.Place()
    char.lastSeen = tonumber(char.lastSeen)
    if s ~= nil then repairSession(s) end
    if s and char.lastSeen and (now - char.lastSeen) <= S.RELOG then
        -- Continue: logged-out time is never added to played.
        self.lastTick = now
        s.endLevel = math.max(tonumber(s.endLevel) or 0, UnitLevel("player") or 0)
        if self.ResumeRuns then self:ResumeRuns(s, now) end
        ns:Fire("SESSION_CHANGED", s)
    else
        local run = self:ActiveRun()
        if run and run.kind == "battleground" then self:LeftMatch(run) end
        self:CloseOpenInstance()
        if s then self:Close(s, char.lastSeen or (s.start + s.played)) end
        self:StartSession(now)
    end
    char.lastSeen = now
    if self.CheckInstance then self:CheckInstance("login") end

    if self.ticker then self.ticker:Cancel() end
    self.ticker = C_Timer.NewTicker(S.HEARTBEAT, function()
        S:Tick()
        S:ConfirmMatch()
    end)
end

function S:OnLogout()
    self:Tick()
    if self.OnLogoutRuns then self:OnLogoutRuns() end
end

---------------------------------------------------------------------------
-- Runs
---------------------------------------------------------------------------
-- Dungeon and raid runs: automatic, with a grace period outside the instance.
local function isAuto(run)
    return run and (run.kind == "dungeon" or run.kind == "raid")
end

local function isBattleground(run)
    return run ~= nil and run.kind == "battleground"
end

-- Whether the player is in a battleground that has its own run.
function S:InBattleground()
    local run = self:ActiveRun()
    return isBattleground(run) and not run.leftAt
end

-- `run.result` of a battleground run: "win", "loss", "draw", "left" (early) or "split" (the match
-- counts for another run). nil is unknown, or not over yet.
local function markLeft(run, at)
    if run.leftAt then return end
    run.leftAt = at
    run.playedAtLeave, run.awayAtLeave = run.played, run.away
    run.wasPausedAtLeave, run.pausedForAtLeave = run.wasPaused, run.pausedFor
    run.statsAtLeave = Stats.Copy(run.stats)
    run.outside = nil
end

local function clearLeft(run)
    run.leftAt, run.playedAtLeave, run.awayAtLeave, run.statsAtLeave = nil, nil, nil, nil
    run.wasPausedAtLeave, run.pausedForAtLeave = nil, nil
    run.zonedOut, run.leftWing, run.outside = nil, nil, nil
end

-- A run's clock with its pauses in it, which never stands still: what tells whether one thing happened
-- before another (Bosses.lua). `at` is a run, or what a run.visit keeps of one.
function S.Clock(at)
    return (at.played or 0) + (at.pausedFor or 0)
end

-- The player zoned out, so the instance may be reset before they are back. Logging out inside is
-- not that, and neither is dying: a ghost runs back to the same instance.
local function markZonedOut(run)
    run.zonedOut = not isGhost() or nil
    -- A second look, after a ghost was raised outside, finds the wing already forgotten.
    run.leftWing = run.leftWing or (type(run.bosses) == "table" and run.bosses.wing) or nil
end

-- Raised outside without a loading screen: from here on it is a trip like any other.
ns:RegisterEvent("PLAYER_UNGHOST", function()
    if not ns.ready or IsInInstance() then return end
    leaveOpen()
    local run = S:ActiveRun()
    if isAuto(run) and run.leftAt and not run.zonedOut then markZonedOut(run) end
end)

-- Back after zoning out. Should it turn out that the instance was reset meanwhile, the run is split
-- here (S:SplitRun): `before` is the run as it was left, `stats` counts what comes in from now on.
local function markReturn(run, now)
    run.visit = {
        -- Where the trip before this one began, by the run's clock.
        earlier = run.visit and run.visit.before.played and S.Clock(run.visit.before),
        start = now, played = run.played, away = run.away, stats = Stats.New(),
        pausedFor = run.pausedFor, wasPaused = run.paused, -- the second: at any time since the return
        outside = outsideOf(run), -- the trip itself: the session's own, should the run be split
        before = { at = run.leftAt, played = run.playedAtLeave, away = run.awayAtLeave,
            stats = run.statsAtLeave, wing = run.leftWing,
            pausedFor = run.pausedForAtLeave, wasPaused = run.wasPausedAtLeave },
    }
end

-- Whether a battleground run whose result gets recorded hasn't seen the end of its match.
local function unfinished(run)
    return isBattleground(run) and run.scored and not run.result and not run.matchDone
end

-- The player is out of the run's match: when it wasn't over, they left it early.
function S:LeftMatch(run)
    if unfinished(run) then run.result = "left" end
end

-- Ends `session`'s active run. A run that was left ends when it was left, with the
-- time after that trimmed off; otherwise it ends at stopTime.
function S:CloseRunOf(session, stopTime)
    local run = session.activeRun and session.runs[session.activeRun]
    session.activeRun = nil
    if not run then return end
    if run.leftAt then
        -- Ends when it was left: time and stats after that belong to the session only.
        run.stop = run.leftAt
        if run.playedAtLeave and run.statsAtLeave then toSession(session, outsideOf(run)) end
        if run.playedAtLeave then run.played, run.away = run.playedAtLeave, run.awayAtLeave end
        if run.statsAtLeave then
            run.stats = run.statsAtLeave
            run.wasPaused, run.pausedFor = run.wasPausedAtLeave, run.pausedForAtLeave -- a pause since then isn't part of it
        end
    else
        run.stop = stopTime
    end
    run.stop = math.max(run.start or 0, run.stop or 0)
    run.visit, run.paused = nil, nil
    if run.leftAt then S:LeftMatch(run) elseif unfinished(run) then run.result = "split" end
    clearLeft(run)
end

-- Closes the active run at `at`. One the player ended themselves (not `auto`) may be followed by another
-- of the same match or instance.
function S:CloseByHand(at, auto)
    local run = self:ActiveRun()
    local match = self:InBattleground()
    local instance = isAuto(run) and (run.leftAt and run.zonedOut and "left" or "inside")
    local left = run and run.leftAt
    self:CloseRunOf(self:Current(), at)
    if auto then return end
    if match then run.openMatch = true end
    if instance then
        self:CloseOpenInstance()
        run.openInstance, run.openLeft = instance, instance == "left" and left or nil
    end
end

function S:StartRun(name, kind)
    local s = self:Current()
    if not s then return end
    self:Tick()
    self.settling = nil
    local now = ns.Now()
    if s.activeRun then
        self:CloseByHand(now, (kind or "manual") ~= "manual")
    end
    local run = {
        name = tostring(name or "Run"), kind = kind or "manual",
        start = now, stop = nil, played = 0, away = 0, leftAt = nil,
        stats = Stats.New(),
        scored = kind == "battleground" or nil, -- its result gets recorded
    }
    s.runs[#s.runs + 1] = run
    s.activeRun = #s.runs
    ns:Fire("RUN_CHANGED", run)
    return run
end

function S:StopRun(stopTime)
    local s = self:Current()
    if not s or not s.activeRun then return end
    self:Tick()
    if not s.activeRun then return end -- the tick may have timed it out
    self:CloseByHand(stopTime or ns.Now())
    ns:Fire("RUN_CHANGED", nil)
end

-- A paused run keeps its place, but nothing counts for it until it is resumed: `run.paused`. The session
-- and the zone go on as ever. `run.wasPaused` stays: its clock isn't how long it took. `run.pausedFor` is
-- for how long it was paused. The tick first, so the time up to now lands on the right side. It works
-- outside the instance too: when the run turns out to have ended where it was left, the pauses since then go
-- with the rest of that time.
local function setPaused(self, on)
    self:Tick()
    local run = self:ActiveRun()
    if not S.CanPause(run) or (run.paused == true) == on then return nil end
    run.paused = on or nil
    if on then
        run.wasPaused = true
        if run.visit then run.visit.wasPaused = true end
    end
    ns:Fire("RUN_CHANGED", run)
    return run
end

-- Both return the run, or nil when there was nothing to do.
function S:PauseRun()
    return setPaused(self, true)
end

function S:ResumeRun()
    return setPaused(self, false)
end

function S:RenameRun(run, name)
    run.name = name
    ns:Fire("RUN_CHANGED", run)
end

-- The battleground run that was stopped by hand while the player is still in its match (openMatch),
-- in this session or the one before. A later run of the match takes it over; otherwise it keeps
-- the match and gets its result.
function S:OpenMatch()
    for _, session in ipairs({ self:Current(), ns.char.sessions[1] }) do
        local list = type(session) == "table" and type(session.runs) == "table" and session.runs or {}
        for i = #list, 1, -1 do
            if type(list[i]) == "table" and list[i].openMatch then return list[i] end
        end
    end
end

-- The player is out of that match.
function S:CloseOpenMatch()
    local open = self:OpenMatch()
    if open then endOpenMatch(open) end
end

-- The instance of the active run was reset while the player was out of it, and they have been back
-- since: the run ends where it was left, and a new one takes everything from the return on. The
-- session's own totals don't change. A pause goes with the part it was in, and one that is still on goes on in
-- the new run. Returns the old run, the new one and the visit that is now the new one; nothing when
-- there was no return. The caller fires RUN_CHANGED.
function S:SplitRun()
    local s = self:Current()
    local run = self:ActiveRun()
    local v = run and not run.leftAt and run.visit
    if not v then return end
    local new = {
        name = run.name, kind = run.kind, start = v.start, played = clamp(run.played - v.played),
        away = clamp((run.away or 0) - (v.away or 0)), stats = v.stats,
        paused = run.paused, wasPaused = v.wasPaused,
        pausedFor = v.wasPaused and clamp((run.pausedFor or 0) - (v.pausedFor or 0)) or nil,
    }
    local before = v.before
    run.stop = math.max(run.start or 0, before.at or v.start)
    run.played, run.away, run.stats = before.played or v.played, before.away, before.stats
    run.paused, run.wasPaused, run.pausedFor = nil, before.wasPaused, before.pausedFor
    run.visit = nil
    toSession(s, v.outside)
    s.runs[#s.runs + 1] = new
    s.activeRun = #s.runs
    return run, new, v
end

-- Ends an automatic run whose grace period outside the instance has run out.
function S:CheckRunTimeout(now)
    local s = self:Current()
    local run = self:ActiveRun()
    if (isAuto(run) or isBattleground(run)) and run.leftAt and (now - run.leftAt) > S.GRACE then
        self:CloseRunOf(s, run.leftAt)
        ns:Fire("RUN_CHANGED", nil)
    end
end

function S:ResumeRuns(_, now)
    -- After a crash there was no logout to mark the run as left.
    local run = self:ActiveRun()
    if isBattleground(run) then markLeft(run, ns.char.lastSeen or now) end
    self:CheckRunTimeout(now)
end

function S:OnLogoutRuns()
    local run = self:ActiveRun()
    if isAuto(run) or isBattleground(run) then markLeft(run, ns.char.lastSeen or ns.Now()) end
end

local function instanceName()
    local name = GetInstanceInfo and GetInstanceInfo()
    if (not name or name == "") and GetRealZoneText then name = GetRealZoneText() end
    if not name or name == "" then name = "Instance" end
    return name
end

---------------------------------------------------------------------------
-- Battlegrounds. The client has no match ID and every match of one battleground shares a
-- map ID, so matches are told apart by when they started and how far along they are.
---------------------------------------------------------------------------
local ENGAGED, COMPLETE = 3, 5 -- Enum.PvPMatchState
S.MATCH_DRIFT = 60             -- start times this close are the same match
S.MATCH_FRESH = 10             -- a loading screen this soon after a run began is still its own

-- The match's state and running time in seconds; nil for whatever can't be read or is still
-- loading (both are 0 then).
local function matchInfo()
    local api = C_PvP
    if not api then return nil end
    local state = api.GetActiveMatchState and ns.PlainNumber(api.GetActiveMatchState())
    if not state or state <= 0 then return nil end
    local duration = api.GetActiveMatchDuration and ns.PlainNumber(api.GetActiveMatchDuration())
    return state, duration and duration > 0 and duration or nil
end

-- Records who won the run's match, from the player's side, once it is over. The client can name a
-- winner before that, and may need a moment after it. The two sides are kept as they were read.
-- `told` is the winner the event named, for when the client's own can't be read.
function S:RecordResult(run, told)
    local api = C_PvP
    if run.result == "split" or run.result == "left" or not (api and api.IsMatchComplete and GetBattlefieldArenaFaction) then return end
    local over = api.IsMatchComplete()
    if ns.Secret(over) or over ~= true then return end
    local winner = api.GetActiveMatchWinner and ns.PlainNumber(api.GetActiveMatchWinner()) or ns.PlainNumber(told)
    local side = ns.PlainNumber((GetBattlefieldArenaFaction()))
    if not winner or not side then return end
    run.matchWinner, run.matchSide = winner, side
    -- 0 Horde, 1 Alliance; anything else is a draw.
    run.result = winner == side and "win" or (winner == 0 or winner == 1) and "loss" or "draw"
end

-- Remembers on the run when its match started and whether it is over.
function S:UpdateMatch(run, now)
    if not isBattleground(run) or run.leftAt then return end
    if self.resumed and self.resumed.run == run then return end -- not yet known to be the same match
    local state, duration = matchInfo()
    if not state then return end
    if state >= COMPLETE then
        run.matchDone = true -- the clock has stopped: no use for the start time
        self:RecordResult(run)
    elseif state >= ENGAGED then
        run.matchDone = nil
        if not run.matchStart and duration then run.matchStart = now - duration end
    else
        run.matchStart, run.matchDone = nil, nil
    end
end

-- Whether the match now running is the run's: true, false, or nil while that can't be told.
local function sameMatch(run, now)
    local state, duration = matchInfo()
    if not state then return nil end
    if state < (run.matchDone and COMPLETE or run.matchStart and ENGAGED or 0) then return false end
    if state < ENGAGED or state >= COMPLETE or not run.matchStart then return true end
    if not duration then return nil end
    return math.abs((now - duration) - run.matchStart) <= S.MATCH_DRIFT
end

-- A run continued before the match could be read is checked as soon as it can be. If it turns
-- out to be another match, the old run still ends when it was left, and whatever came in since
-- then (a moment, normally) counts for the session only.
function S:ConfirmMatch()
    local resumed, run = self.resumed, self:ActiveRun()
    if not resumed then return end
    if resumed.run ~= run or run.leftAt then
        self.resumed = nil
        return
    end
    local now = ns.Now()
    local same = sameMatch(run, now)
    if same == nil then return end
    self.resumed = nil
    if not same then
        local since = Zones.Beyond(Zones.Of(run), Zones.Of(resumed))
        run.leftAt, run.playedAtLeave, run.awayAtLeave, run.statsAtLeave = resumed.leftAt, resumed.played, resumed.away, resumed.stats
        run.outside = { at = run.leftAt, zones = { [Zones.INSTANCE] = since } }
        local name, map = run.name, run.mapID
        run = self:StartRun(name, "battleground")
        run.mapID = map
    end
    self:UpdateMatch(run, now)
end

local function mapID()
    if not GetInstanceInfo then return nil end
    return ns.PlainNumber((select(8, GetInstanceInfo())))
end

-- `arrived`: a loading screen that wasn't a login or a reload just ended.
function S:CheckBattleground(run, now, arrived)
    local name, map = instanceName(), mapID()
    local same, known = false, nil
    if isBattleground(run) then
        if map and run.mapID then same = map == run.mapID else same = name == run.name end
        if run.leftAt then
            known = sameMatch(run, now)
            same = same and known ~= false
        elseif arrived and now - (run.start or now) > S.MATCH_FRESH then
            same = false -- there is no loading screen inside a match: this is the next one
        end
    end
    if not same then
        if isBattleground(run) then self:LeftMatch(run) end
        local open = self:OpenMatch()
        if open and (arrived or (map and open.mapID and map ~= open.mapID) or sameMatch(open, now) == false) then
            self:CloseOpenMatch()
            open = nil
        end
        run = self:StartRun(name, "battleground")
        run.mapID = map
        if open then self:CarryOver(open, run) end
    elseif run.leftAt then
        if known == nil then
            self.resumed = { run = run, leftAt = run.leftAt, played = run.playedAtLeave, away = run.awayAtLeave, stats = run.statsAtLeave }
        end
        clearLeft(run)
        ns:Fire("RUN_CHANGED", run)
    end
    self:UpdateMatch(run, now)
end

-- Ends a battleground run the player isn't in any more. There is no way back into a match.
function S:LeaveBattleground(run, now, inInstance)
    local late = not run.leftAt and not inInstance
    self:LeftMatch(run)
    self:CloseRunOf(self:Current(), now)
    self.settling = late and { run = run, till = GetTime() + S.BG_SETTLE } or nil
    ns:Fire("RUN_CHANGED", nil)
end

-- Starts the run of the dungeon or raid the player is in. When they stopped one there by hand and are still in
-- the same instance, this one joined it midway (`partial`): what is dead stays dead, and it is neither a
-- full clear nor a time to compare. Once they have been out that can't be told, as the instance may
-- have been reset. When the stopped run had killed a boss that a clear needs, its next death tells
-- (Bosses:Remember); otherwise the run counts as joined midway. An instance left for as long as ends a
-- session (S.RELOG) is taken to be a new one.
function S:StartInstanceRun(instanceType)
    local name, kind = instanceName(), instanceType == "raid" and "raid" or "dungeon"
    local open = self:OpenInstance()
    if open and ns.Now() - (tonumber(open.openLeft) or ns.Now()) > S.RELOG then
        self:CloseOpenInstance()
        open = nil
    end
    local where = open and open.name == name and open.kind == kind and open.openInstance
    local killed = where == "left" and ns.HistoryData.BossCount({ kind = "run", record = open }) or 0
    self:CloseOpenInstance()
    local run = self:StartRun(name, kind)
    if where and killed == 0 then run.partial = true end
    if where == "inside" then self:CarryOver(open, run) elseif where then ns.Bosses:Remember(open, run) end
    return run
end

-- The play button's run: of the dungeon or raid the player is in. nil when they are in neither.
function S:StartHere()
    local inInstance, instanceType = IsInInstance()
    if not inInstance or (instanceType ~= "party" and instanceType ~= "raid") then return nil end
    return self:StartInstanceRun(instanceType)
end

-- Zone handler: starts, continues or leaves automatic runs. `reason` is "login" at
-- PLAYER_LOGIN and "arrived" after a loading screen that wasn't a login or a reload.
function S:CheckInstance(reason)
    local s = self:Current()
    if not ns.ready or not s then return end
    self:Tick()
    local now = ns.Now()
    local inInstance, instanceType = IsInInstance()
    local run = self:ActiveRun()
    if inInstance then self.settling = nil end
    local inMatch = inInstance and instanceType == "pvp"
    local inDungeon = inInstance and (instanceType == "party" or instanceType == "raid")
    if not inMatch and reason ~= "login" then self:CloseOpenMatch() end
    if not inDungeon and reason ~= "login" then leaveOpen() end
    if inMatch or (isBattleground(run) and not inDungeon) then
        -- The map and the match aren't reliable yet at PLAYER_LOGIN; the world appears right after.
        if reason == "login" then return end
        if inMatch then
            self:CheckBattleground(run, now, reason == "arrived")
        else
            self:LeaveBattleground(run, now, inInstance)
        end
    elseif inDungeon then
        if isAuto(run) and run.name == instanceName() then
            if run.leftAt then
                if run.zonedOut then markReturn(run, now) end
                clearLeft(run)
                ns:Fire("RUN_CHANGED", run)
            end
        else
            -- Stopped by hand here: it stays that way, or as the manual run started since, until they play or go out.
            local open = self:OpenInstance()
            if open and open.openInstance == "inside" and open.name == instanceName() then return end
            if isBattleground(run) then self:LeftMatch(run) end
            self:StartInstanceRun(instanceType)
        end
    elseif isAuto(run) and not run.leftAt then
        markLeft(run, now)
        markZonedOut(run) -- before RUN_CHANGED: the boss list forgets the wing on leaving
        ns:Fire("RUN_CHANGED", run)
    elseif isAuto(run) and not run.zonedOut and reason ~= "login" then -- "outside" isn't certain yet at login
        markZonedOut(run) -- left by logging out inside, and now outside after all
    end
end

-- The map and the flight can lag behind the event that tells of a change.
S.LOOK_AGAIN = 2
local looking = false
local function lookAgain()
    if looking or not ns.ready then return end
    looking = true
    C_Timer.After(S.LOOK_AGAIN, function()
        looking = false
        S:Look(ns.Now())
    end)
end

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
    S:CheckInstance(not isLogin and not isReload and "arrived" or nil)
    lookAgain()
end)
ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
    S:CheckInstance()
    lookAgain()
end)
-- A flight takes the controls when it starts and gives them back when it lands.
local function controls()
    if not ns.ready then return end
    S:Look(ns.Now())
    lookAgain()
end
ns:RegisterEvent("PLAYER_CONTROL_LOST", controls)
ns:RegisterEvent("PLAYER_CONTROL_GAINED", controls)

local function updateMatch()
    if not ns.ready then return end
    S:ConfirmMatch()
    local run = S:ActiveRun()
    if run then S:UpdateMatch(run, ns.Now()) end
end
ns:RegisterEvent("PVP_MATCH_STATE_CHANGED", updateMatch)
ns:RegisterEvent("PVP_MATCH_ACTIVE", updateMatch)
S.RESULT_RETRY = 2 -- seconds after the end to look again for a winner that wasn't there yet
ns:RegisterEvent("PVP_MATCH_COMPLETE", function(_, winner)
    if not ns.ready then return end
    local run = S:InBattleground() and S:ActiveRun() or S:OpenMatch()
    if not run then return end
    -- Not while the run still has to be matched: that compares with what it knew before.
    if S.resumed and S.resumed.run == run then return end
    run.matchDone = true
    if run.openMatch and run.result == "split" then
        run.result, run.partial = nil, true -- no other run of the match followed
    end
    S:RecordResult(run, winner)
    if not run.result then
        C_Timer.After(S.RESULT_RETRY, function()
            if (S:ActiveRun() == run and not run.leftAt) or run.openMatch then S:RecordResult(run, winner) end
        end)
    end
end)

---------------------------------------------------------------------------
-- Routing
---------------------------------------------------------------------------
-- The counter sets that count what happens now: the session's and its active run's, and that of the
-- visit since the run was last returned to. `zone` on the list is the record of the zone, if it counts there.
function S:Sets()
    local s = self:Current()
    if not ns.ready or not s then return {} end
    local run = self:ActiveRun()
    local zone = self:ZoneRecord()
    if not run or run.paused then return { s.stats, zone = zone } end
    return { s.stats, run.stats, run.visit and run.visit.stats or nil, zone = zone }
end

local function each(fn)
    local sets = S:Sets()
    for _, set in ipairs(sets) do fn(set) end
    return sets.zone
end

-- PvP rewards and reputation can arrive a moment after the player has left the match.
local function eachLate(fn)
    each(fn)
    local settling = S.settling
    if not settling then return end
    if GetTime() <= settling.till then fn(settling.run.stats) else S.settling = nil end
end

ns:On("XP", function(source, n)
    Zones.Add(each(function(set) Stats.AddXP(set, source, n) end), "xp", n)
end)
ns:On("GOLD", function(source, n)
    local zone = each(function(set) Stats.AddGold(set, source, n) end)
    local coin = source == "loot" or source == "quest"
    if coin or source == "vendor" then Zones.Add(zone, "gold", n) end
    if coin then
        Zones.Add(zone, "farm", n)
        Zones.Add(zone, "auction", n)
    end
end)
ns:On("REPAIR", function(n) each(function(set) Stats.AddRepair(set, n) end) end)
ns:On("DEATH", function() Zones.Add(each(function(set) Stats.AddDeath(set) end), "deaths", 1) end)
ns:On("LOOT_VALUE", function(n, sets)
    for _, set in ipairs(sets) do Stats.AddLootValue(set, n) end
    Zones.Add(sets.zone, "farm", n)
end)
ns:On("AUCTION_VALUE", function(n, sets)
    for _, set in ipairs(sets) do Stats.AddAuctionValue(set, n) end
    Zones.Add(sets.zone, "auction", n)
end)
ns:On("KILL", function() Zones.Add(each(function(set) Stats.AddKill(set) end), "kills", 1) end)
ns:On("LOOT", function(link, qty, quality)
    local threshold = ns.db and ns.db.settings.notableQuality or 2
    each(function(set) Stats.AddLoot(set, link, qty, quality, threshold) end)
end)

ns:On("HONOR", function(n) eachLate(function(set) Stats.AddHonor(set, n) end) end)
ns:On("HONOR_KILL", function(n) eachLate(function(set) Stats.AddHonorKills(set, n) end) end)
ns:On("KILLING_BLOW", function(n) eachLate(function(set) Stats.AddKillingBlows(set, n) end) end)
ns:On("RANK_POINTS", function(n) eachLate(function(set) Stats.AddRankPoints(set, n) end) end)
ns:On("JUMP", function(streak) each(function(set) Stats.AddJump(set, streak) end) end)
ns:On("REP", function(id, name, delta) eachLate(function(set) Stats.AddRep(set, id, name, delta) end) end)

ns:RegisterEvent("PLAYER_LEVEL_UP", function(_, level)
    local s = S:Current()
    if not ns.ready or not s then return end
    level = tonumber(level) or UnitLevel("player") or 0
    s.endLevel = math.max(tonumber(s.endLevel) or 0, level)
    ns.char.level = level
end)
