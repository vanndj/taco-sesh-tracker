-- Pause and leaving a dungeon, in every combination: every coin, kill and second counts once.
local ANTUSUL = 595
local MAP = { ["Zul'Farrak"] = 209 }
local FIELDS = { "played", "away", "xp", "kills", "gold" }

local function cur(ns) return ns.Session:Current() end
local function run(ns) return ns.Session:ActiveRun() end
local function runs(ns) return cur(ns).runs end

local function quiet()
    for _, t in ipairs(mock.tickers) do if t.interval < 60 then t:Cancel() end end
end
local function enter(name, kind)
    name = name or "Zul'Farrak"
    mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, kind or "party", name, MAP[name]
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function leave()
    mock.inInstance, mock.instanceType, mock.mapID = false, "none", nil
    FireEvent("PLAYER_ENTERING_WORLD", false, false)
end
local function reset() FireEvent("CHAT_MSG_SYSTEM", "Zul'Farrak has been reset.") end
local function kill(id, name) FireEvent("ENCOUNTER_END", id, name or "Boss", 1, 5, 1, {}) end
local function inside(name, kind)
    local ns = boot()
    enter(name, kind)
    return ns
end

-- The places of a session are its totals, with nothing left over.
local function adds(ns, s, label)
    local places, sum, whole = ns.Zones.OfSession(s), {}, ns.Zones.Of(s)
    for key, rec in pairs(places) do
        ok(key ~= "rest", label .. ": something was left over")
        for _, f in ipairs(FIELDS) do sum[f] = (sum[f] or 0) + (rec[f] or 0) end
    end
    for _, f in ipairs(FIELDS) do eq(sum[f] or 0, whole[f] or 0, label .. ", places " .. f) end
end

---------------------------------------------------------------------------
-- The matrix. Seven stretches of play, each with amounts of its own, so a sum tells which ones are in it:
-- 1-2 inside, 3-5 outside, 6-7 inside again. Pause is pressed or not between 1 and 2, 3 and 4, 4 and 5, 6 and 7.
---------------------------------------------------------------------------
local function amounts(i) return { played = 70 + 2 ^ i, away = i % 2 == 0 and 70 + 2 ^ i or 0, xp = 2 ^ i, kills = i, gold = 100 * 2 ^ i } end

local function stretch(ns, i)
    local n = amounts(i)
    mock.away = n.away > 0; FireEvent("PLAYER_FLAGS_CHANGED", "player")
    Tick(n.played)
    ns:Fire("XP", "kill", n.xp); ns:Fire("GOLD", "loot", n.gold)
    for _ = 1, n.kills do ns:Fire("KILL") end
    mock.away = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
end

local function sumOf(list)
    local out = {}
    for _, f in ipairs(FIELDS) do out[f] = 0 end
    for _, i in ipairs(list) do for f, n in pairs(amounts(i)) do out[f] = out[f] + n end end
    return out
end
local function same(ns, record, list, label)
    local have, want = ns.Zones.Of(record), sumOf(list)
    for _, f in ipairs(FIELDS) do eq(have[f] or 0, want[f], label .. " " .. f) end
end

local ENDS = { "returned", "timed out", "stopped outside", "reset outside", "reset seen inside", "boss dies again" }

local function case(presses, way, finish)
    local label = table.concat({ way, finish, tostring(presses[1]), tostring(presses[2]), tostring(presses[3]), tostring(presses[4]) }, " ")
    local ns = inside(); quiet()
    local paused, state = false, {}
    -- With "reload", there is one at every step, or a short time offline.
    local logins = 0
    local function step()
        if way == "reload" then
            logins = logins + 1
            ns = relog(logins % 2 == 0 and 60 or 0); quiet()
        end
        eq(run(ns) and run(ns).paused == true, paused, label .. ", paused")
    end
    local function press(k)
        if not presses[k] then return end
        paused = not paused
        ok(paused and ns.Session:PauseRun() or not paused and ns.Session:ResumeRun(), label .. ", press " .. k)
    end
    local function play(i) state[i] = paused; stretch(ns, i); step(); adds(ns, cur(ns), label .. ", after " .. i) end
    local function counted(from, to)
        local out = {}
        for i = from, to do if not state[i] then out[#out + 1] = i end end
        return out
    end

    kill(ANTUSUL); play(1); press(1); play(2)
    if way == "ghost" then mock.ghost = true end
    leave(); play(3); press(2); play(4); press(3); play(5)
    local all = { 1, 2, 3, 4, 5 }
    local first, second = runs(ns)[1], nil
    local ever = presses[1] or presses[2] or presses[3] or presses[4] or false
    if finish == "timed out" then
        local before = cur(ns).played
        Tick(700); ns.Session:Tick()
        cur(ns).played = before -- what the matrix doesn't count, in both places
        local z = cur(ns).zones; z.unknown.played = z.unknown.played - 700
    elseif finish == "stopped outside" then ns.Session:StopRun()
    elseif finish == "reset outside" then reset()
    else
        enter(); mock.ghost = false
        play(6); press(4); play(7); all = { 1, 2, 3, 4, 5, 6, 7 }
        if finish == "reset seen inside" then reset() elseif finish == "boss dies again" then kill(ANTUSUL) end
    end
    first = runs(ns)[1]
    same(ns, cur(ns), all, label .. ", session"); adds(ns, cur(ns), label)
    if finish == "returned" then
        eq(#runs(ns), 1, label); same(ns, first, counted(1, 7), label .. ", run")
        eq(first.wasPaused == true, ever, label .. ", mark"); eq(first.paused == true, paused, label)
    else
        same(ns, first, counted(1, 2), label .. ", first run"); eq(first.wasPaused == true, presses[1], label .. ", first mark")
        eq(first.paused, nil, label); ok(first.stop, label)
        second = runs(ns)[2]
        if finish == "reset seen inside" or finish == "boss dies again" then
            same(ns, second, counted(6, 7), label .. ", second run"); eq(run(ns), second, label)
            eq(second.wasPaused == true, state[6] or state[7], label .. ", second mark"); eq(second.paused == true, paused, label .. ", second paused")
            if finish == "boss dies again" then
                eq(second.bosses.kills["e" .. ANTUSUL].at, second.played, label .. ", kill time"); ok(first.bosses.kills["e" .. ANTUSUL], label)
            end
        else
            eq(second, nil, label); eq(run(ns), nil, label)
        end
    end
    if run(ns) then ns.Session:StopRun() end
    local s = cur(ns)
    ns.Session:NewSession(); adds(ns, s, label .. ", closed"); same(ns, s, all, label .. ", closed")
end

for _, way in ipairs({ "zone", "ghost", "reload" }) do
    for _, finish in ipairs(ENDS) do
        local split = finish == "reset seen inside" or finish == "boss dies again"
        -- A corpse run splits nothing.
        if not (way == "ghost" and split) then
            test("pause and leaving, " .. way .. ", " .. finish .. ": everything counts once", function()
                for n = 0, 15 do
                    case({ n % 2 == 1, math.floor(n / 2) % 2 == 1, math.floor(n / 4) % 2 == 1, n >= 8 }, way, finish)
                end
            end)
        end
    end
end
