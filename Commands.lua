-- Taco Sesh Tracker: /taco subcommands, and sharing a summary to chat.
local _, ns = ...

local CHANNELS = { say = "SAY", party = "PARTY", raid = "RAID", guild = "GUILD", whisper = "WHISPER",
    instance = "INSTANCE_CHAT", officer = "OFFICER", yell = "YELL" }

local function send(msg, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not fn then return end
    local ok, err = pcall(fn, msg, chatType, nil, target)
    if not ok then ns.Print("Couldn't send to chat: " .. tostring(err)) end
end

-- A battleground or group finder group talks in instance chat, not in party or raid.
local function inInstanceGroup()
    local category = LE_PARTY_CATEGORY_INSTANCE
    if not category then return false end
    return (IsInGroup and IsInGroup(category)) or (IsInRaid and IsInRaid(category)) or false
end

-- Whether it is the session being played, or a run of it that isn't closed.
local function isLive(record)
    local current = ns.Session and ns.Session:Current()
    if not current then return false end
    if record == current then return true end
    for _, run in ipairs(current.runs or {}) do
        if run == record then return not run.stop end
    end
    return false
end

-- When it was, for a record that isn't from today: "Dec 20". What is being played is now.
local function dayOf(record)
    if isLive(record) then return nil end
    local t = ns.Totals.Time(record.start) or ns.Totals.Time(record.stop)
    if not t or ns.Totals.Day(t) == ns.Totals.Day(time()) then return nil end
    local text = date("%b ", t) .. tonumber(date("%d", t))
    return date("%Y", t) == date("%Y", time()) and text or (text .. ", " .. date("%Y", t))
end

-- The message about `record`. `label` names a run; a session goes by its name in History.
function ns.ShareMessage(record, label)
    if not label and record.stats and record.runs then
        local title = ns.HistoryData.Title({ kind = "session", record = record })
        -- "Level 20" or "Session" says nothing about what was done.
        if title ~= "Session" and not title:match("^Level %d+$") then label = title end
    end
    return ns.Format.Summary(record, label, dayOf(record))
end

-- Where the Share button can post to right now.
function ns.ShareChannels()
    local list = {}
    local function add(text, chatType) list[#list + 1] = { text = text, chatType = chatType } end
    local home = LE_PARTY_CATEGORY_HOME
    if inInstanceGroup() then add("Instance", "INSTANCE_CHAT") end
    if IsInRaid and IsInRaid(home) then add("Raid", "RAID") end
    if IsInGroup and IsInGroup(home) then add("Party", "PARTY") end
    if IsInGuild and IsInGuild() then add("Guild", "GUILD") end
    add("Say", "SAY")
    return list
end

ns.SendChat = send

-- Posts a summary of `record` (a session or run). channelArg: "say", "party", "raid", "instance",
-- "guild", "whisper <name>"; default is the instance group, then raid, then party, then say.
function ns.Share(record, label, channelArg)
    if not record then return end
    local msg = ns.ShareMessage(record, label)
    local word, target = tostring(channelArg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = (word or ""):lower()
    local chatType = CHANNELS[word]
    if word ~= "" and not chatType then
        ns.Print("Unknown channel '" .. word .. "'. Use say, party, raid, instance, guild or whisper <name>.")
        return
    end
    if chatType == "WHISPER" then
        if target == "" then
            ns.Print("Usage: /taco share whisper <name>")
            return
        end
    else
        target = nil
    end
    if not chatType then
        if inInstanceGroup() then
            chatType = "INSTANCE_CHAT"
        elseif IsInRaid and IsInRaid() then
            chatType = "RAID"
        elseif IsInGroup and IsInGroup() then
            chatType = "PARTY"
        else
            chatType = "SAY"
        end
    end
    send(msg, chatType, target)
end

local function toggle(moduleName)
    local m = ns[moduleName]
    if m and m.Toggle then m:Toggle() end
end

local HELP = {
    "/taco - show or hide history",
    "/taco live - show or hide the live window",
    "/taco run <name> - start a manual run",
    "/taco run stop - stop the active run",
    "/taco run pause - pause the run: what you earn counts for the session only",
    "/taco run resume - go on with a paused run",
    "/taco new - end the current session and start a new one",
    "/taco minimap - show or hide the minimap button",
    "/taco settings - open the settings page",
    "/taco share [say|party|raid|instance|guild|whisper <name>] - post the current session to chat",
    "/taco export - copy your history as a table or text",
    "/taco bug - report a problem",
}

function ns.PrintHelp()
    ns.Print("v" .. ns.VERSION .. " commands" .. (ns.seshClaimed and " (/sesh works too)" or "") .. ":")
    for i = 1, #HELP do
        DEFAULT_CHAT_FRAME:AddMessage("  " .. HELP[i])
    end
end

ns.slash[""] = function() toggle("History") end
ns.slash.live = function() toggle("LiveWindow") end
ns.slash.minimap = function() toggle("MinimapButton") end
ns.slash.help = function() ns.PrintHelp() end
ns.slash.settings = function() ns.Options:Open() end
ns.slash.options = ns.slash.settings -- released in 0.19.0, kept unlisted
ns.slash.export = function() ns.ExportBox:Open() end
ns.slash.bug = function() ns.ReportBox:Open() end

local function pauseRun(pause)
    local run = ns.Session:ActiveRun()
    if not run then
        ns.Print("No run is active.")
    elseif not ns.Session.CanPause(run) then
        ns.Print("A battleground run can't be paused.")
    elseif pause then
        if not ns.Session:PauseRun() then return ns.Print("The run is already paused.") end
        ns.Print("Run paused: " .. run.name .. " (" .. ns.Format.Duration(run.played) .. ").")
    else
        if not ns.Session:ResumeRun() then return ns.Print("The run isn't paused.") end
        ns.Print("Run resumed: " .. run.name .. ".")
    end
end

ns.slash.run = function(rest)
    if rest == "" then
        ns.Print("Usage: /taco run <name>, or /taco run stop, pause or resume")
    elseif rest:lower() == "pause" or rest:lower() == "resume" then
        pauseRun(rest:lower() == "pause")
    elseif rest:lower() == "stop" then
        if ns.Session:ActiveRun() then
            local run = ns.Session:ActiveRun()
            ns.Session:StopRun()
            ns.Print("Run ended: " .. run.name .. " (" .. ns.Format.Duration(run.played) .. ").")
        else
            ns.Print("No run is active.")
        end
    else
        ns.StartManualRun(rest)
    end
end

-- The live window's play button: inside a dungeon or raid its own run, anywhere else a manual one of this name.
function ns.StartRunHere(name)
    local run = ns.Session:StartHere()
    if not run then return ns.StartManualRun(name) end
    ns.Print("Run started: " .. run.name .. ".")
end

function ns.StartManualRun(name)
    ns.Session:StartRun(name, "manual")
    ns.Print("Run started: " .. name .. ".")
end

local ASK_AFTER = 600 -- seconds played from which closing a session is worth a question

local function newSession()
    ns.Session:NewSession()
    ns.Print("Started a new session.")
end

-- A new session asked for by hand, from the command, the menu or the key: it asks first when there
-- is something to lose. Automatic ones don't come through here.
ns.slash.new = function()
    local s = ns.Session:Current()
    ns.Session:Tick()
    local worth = s and ((tonumber(s.played) or 0) >= ASK_AFTER or ns.Session:ActiveRun() ~= nil)
    if not (worth and StaticPopup_Show and StaticPopupDialogs) then return newSession() end
    StaticPopupDialogs.TACOSESH_NEW_SESSION = {
        text = "Start a new session? This closes the current one, and it can't be undone.",
        button1 = "New session",
        button2 = "Keep",
        -- Not when another session began while the question was open.
        OnAccept = function(_, data)
            if data == ns.Session:Current() then return newSession() end
            ns.Print("A new session had already started.")
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("TACOSESH_NEW_SESSION", nil, nil, s)
end

ns.slash.share = function(rest)
    ns.Share(ns.Session:Current(), nil, rest ~= "" and rest or nil)
end
