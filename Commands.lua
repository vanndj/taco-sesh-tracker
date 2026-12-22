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

-- Posts a summary of `record` (a session or run). channelArg: "say", "party", "raid", "instance",
-- "guild", "whisper <name>"; default is the instance group, then raid, then party, then say.
function ns.Share(record, label, channelArg)
    if not record then return end
    local msg = ns.Format.Summary(record, label)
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

ns.slash.run = function(rest)
    if rest == "" then
        ns.Print("Usage: /taco run <name>  or  /taco run stop")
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

-- Also behind the live window's name box, where "stop" is a name like any other.
function ns.StartManualRun(name)
    ns.Session:StartRun(name, "manual")
    ns.Print("Run started: " .. name .. ".")
end

ns.slash.new = function()
    ns.Session:NewSession()
    ns.Print("Started a new session.")
end

ns.slash.share = function(rest)
    ns.Share(ns.Session:Current(), nil, rest ~= "" and rest or nil)
end
