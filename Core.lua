-- Taco Sesh Tracker: namespace, modules, events, callbacks, saved data and slash dispatch.
local ADDON_NAME, ns = ...
_G.TacoSeshTracker = ns

ns.VERSION = "0.28.0"
ns.DB_VERSION = 2
ns.ICON = "Interface\\AddOns\\TacoSeshTracker\\Media\\icon.tga"

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------
ns.moduleOrder = {}

function ns:NewModule(name)
    local module = { name = name }
    self[name] = module
    self.moduleOrder[#self.moduleOrder + 1] = module
    return module
end

local function forEachModule(method, ...)
    for i = 1, #ns.moduleOrder do
        local module = ns.moduleOrder[i]
        if type(module[method]) == "function" then
            module[method](module, ...)
        end
    end
end

---------------------------------------------------------------------------
-- Internal callbacks (GOLD, XP, KILL, LOOT, SESSION_CHANGED, RUN_CHANGED, ...)
---------------------------------------------------------------------------
ns.callbacks = {}

function ns:On(name, fn)
    local list = self.callbacks[name]
    if not list then
        list = {}
        self.callbacks[name] = list
    end
    list[#list + 1] = fn
end

function ns:Fire(name, ...)
    local list = self.callbacks[name]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- Returns false if the client doesn't know the event; that only disables the one feature.
-- pcall does NOT protect against forbidden events (e.g. COMBAT_LOG_EVENT_UNFILTERED since
-- 12.0): the client raises ADDON_ACTION_FORBIDDEN instead of an error. Never pass those here.
function ns:RegisterEvent(event, fn)
    local list = eventHandlers[event]
    if not list then
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
        list = {}
        eventHandlers[event] = list
    end
    list[#list + 1] = fn
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for i = 1, #list do
        list[i](event, ...)
    end
end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Now()
    return time()
end

-- Secret values (12.0) can't be compared, used in arithmetic or used as table keys by addon code.
function ns.Secret(v)
    return issecretvalue ~= nil and issecretvalue(v) and true or false
end

-- v when it is a number addon code may use, otherwise nil.
function ns.PlainNumber(v)
    if ns.Secret(v) or type(v) ~= "number" then return nil end
    return v
end

function ns.Print(msg)
    local frame = DEFAULT_CHAT_FRAME
    if frame then
        frame:AddMessage(ns.Theme:Code("text.chatPrefix") .. "Taco Sesh:|r " .. tostring(msg))
    end
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local defaults = {
    version = ns.DB_VERSION,
    settings = {
        live = { shown = true, locked = false, hero = "auto", bossesFolded = false, scale = 1, compact = false,
            bossKilledOpen = false, bossRaresOpen = false },
        minimap = { hide = false, angle = 220 },
        notableQuality = 2,
        showAuctionValue = true, -- "Farm value (auction)", wherever it shows
    },
    characters = {},
    jumpers = {}, -- [player GUID] = { jumps, bestStreak }; see Jumps.lua
    zoneNames = {}, -- [map ID] = name; see Zones.lua
    charSettings = {}, -- [player GUID] = { theme }; see ThemeManager.lua
}

function ns.CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ns.CopyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

-- Ordered schema migrations: migrations[n] upgrades a DB from version n-1 to n.
local migrations = {}

local function moveMailToLoot(stats, n)
    stats.gold.mail, stats.gold.loot = stats.gold.mail - n, (tonumber(stats.gold.loot) or 0) + n
end

-- What a record's counters hold as mail gold; 0 when they can't be read.
local function mailGold(stats)
    local gold = type(stats) == "table" and stats.gold
    return type(gold) == "table" and type(gold.mail) == "number" and gold.mail or 0
end

-- Up to 0.5.0 the mailbox was never seen closing, so gold looted afterwards was saved as mail.
-- There is no mailbox inside an instance: what those runs have as mail is (nearly always) loot. Left alone are
-- gold outside of runs, where the two can't be told apart, and runs with a trip to a vendor,
-- which may have passed a mailbox too. A run's totals stay the same.
local INSTANCES = { dungeon = true, raid = true, battleground = true }
migrations[2] = function(db)
    local function repair(session)
        if type(session) ~= "table" or type(session.runs) ~= "table" then return end
        for _, run in pairs(session.runs) do
            if type(run) == "table" and INSTANCES[run.kind] then
                -- A run that was left ends with the counters it had then.
                local stats = run.statsAtLeave or run.stats
                local n = mailGold(stats)
                if n > 0 and n <= mailGold(run.stats) and n <= mailGold(session.stats)
                    and (tonumber(stats.gold.vendor) or 0) == 0 then
                    moveMailToLoot(run.stats, n)
                    if run.statsAtLeave then moveMailToLoot(run.statsAtLeave, n) end
                    moveMailToLoot(session.stats, n)
                end
            end
        end
    end
    for _, char in pairs(db.characters) do
        if type(char) == "table" then
            repair(char.current)
            for _, session in pairs(type(char.sessions) == "table" and char.sessions or {}) do repair(session) end
        end
    end
end

function ns:InitDB()
    if type(TacoSeshDB) ~= "table" then TacoSeshDB = {} end
    local db = TacoSeshDB
    local from = tonumber(db.version) or ns.DB_VERSION
    ns.CopyDefaults(db, defaults)
    for v = from + 1, ns.DB_VERSION do
        if migrations[v] then migrations[v](db) end
    end
    db.version = ns.DB_VERSION
    self.db = db
    return db
end

function ns:InitCharacter()
    self.playerKey, self.char = ns.Characters:Open()
    return self.char
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
ns:RegisterEvent("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME or ns.initialized then return end
    ns.initialized = true
    ns:InitDB()
    forEachModule("OnInit")
end)

ns:RegisterEvent("PLAYER_LOGIN", function()
    if not ns.initialized then return end
    ns:InitCharacter()
    ns.ready = true
    forEachModule("OnLogin")
end)

-- Some values are still loading at PLAYER_LOGIN. OnWorld runs once, when the world first
-- appears after a login or reload; modules that compare with a baseline take it there and
-- ignore events until then (ns.inWorld).
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if not ns.ready or ns.inWorld then return end
    ns.inWorld = true
    ns.ClaimSesh() -- by now every addon has had ADDON_LOADED and PLAYER_LOGIN to register its own
    forEachModule("OnWorld")
end)

ns:RegisterEvent("PLAYER_LOGOUT", function()
    if not ns.ready then return end
    forEachModule("OnBeforeLogout") -- count what is still pending, before records are sealed
    forEachModule("OnLogout")
end)

---------------------------------------------------------------------------
-- Slash commands: ns.slash[cmd] = function(rest) ... end
---------------------------------------------------------------------------
ns.slash = {}

function ns.HandleSlash(input)
    if not ns.ready then return end
    input = tostring(input or ""):match("^%s*(.-)%s*$")
    local cmd, rest = input:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local handler = ns.slash[cmd] or ns.slash.help
    if handler then handler(rest or "") end
end

SLASH_TACOSESH1 = "/taco"
SlashCmdList["TACOSESH"] = ns.HandleSlash

-- /sesh is a short alias that other addons use too, so it is ours only when nobody else has it.
-- The client runs commands from hash_SlashCmdList, which it fills from SlashCmdList and the
-- SLASH_* globals the first time it reads a typed line; the last one in wins, silently.
local function seshTaken()
    if hash_SlashCmdList and hash_SlashCmdList["/SESH"] then return true end
    for name, command in pairs(_G) do
        if type(name) == "string" and name:find("^SLASH_") and not name:find("^SLASH_TACOSESH")
            and type(command) == "string" and command:lower() == "/sesh" then
            return true
        end
    end
    return false
end

-- A list of its own: the client may have imported TACOSESH already, and reads each list once.
function ns.ClaimSesh()
    if seshTaken() then return end
    SLASH_TACOSESHALIAS1 = "/sesh"
    SlashCmdList["TACOSESHALIAS"] = ns.HandleSlash
    ns.seshClaimed = true
end
