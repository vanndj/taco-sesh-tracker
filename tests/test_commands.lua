test("summary text", function()
    local ns = boot()
    local s = ns.Session:Current()
    s.played = 4320; s.stats.xp.kill = 17800; s.stats.gold.loot = 49500; s.stats.kills = 212
    eq(ns.Format.Summary(s), "Taco Sesh: 1h12m, 17,800 XP (14.8k/hr), +4g95s net, 212 kills")
    ok(ns.Format.Summary(s, "The Deadmines"):find("^Taco Sesh — The Deadmines: 1h12m"))
end)

test("summary omits xp when none was earned", function()
    local ns = boot()
    local s = ns.Session:Current()
    s.played = 600; s.stats.kills = 3
    eq(ns.Format.Summary(s), "Taco Sesh: 10m, +0c net, 3 kills")
end)

test("share picks group channel by default and honors whisper", function()
    local ns = boot(function(m) m.group = { { name = "Bob" } } end)
    SlashCmdList.TACOSESH("share")
    eq(mock.chatSent[1].chatType, "PARTY")
    SlashCmdList.TACOSESH("share whisper Bob")
    eq(mock.chatSent[2].chatType, "WHISPER"); eq(mock.chatSent[2].target, "Bob")
end)

test("share defaults to say when solo", function()
    boot(); SlashCmdList.TACOSESH("share")
    eq(mock.chatSent[1].chatType, "SAY")
end)

test("run commands", function()
    local ns = boot()
    SlashCmdList.TACOSESH("run Mageroyal farm")
    eq(ns.Session:ActiveRun().name, "Mageroyal farm")
    SlashCmdList.TACOSESH("run stop")
    eq(ns.Session:ActiveRun(), nil)
end)

test("new starts a fresh session", function()
    local ns = boot(); SlashCmdList.TACOSESH("new")
    eq(#ns.char.sessions, 1)
end)

test("unknown command prints help", function()
    boot(); SlashCmdList.TACOSESH("wat")
    ok(table.concat(mock.printed, "\n"):find("/taco run"))
end)

-- Share channel

local function shared(setup, args, before)
    boot(setup)
    if before then before() end
    SlashCmdList.TACOSESH(args or "share")
    return mock.chatSent[1] and mock.chatSent[1].chatType
end

local function battleground(m)
    m.group = { { name = "Bob" } }
    m.raid, m.instanceGroup = true, true
end

test("share picks the instance channel in an instance group, raid or not", function()
    eq(shared(battleground), "INSTANCE_CHAT")
    eq(shared(function(m) m.group = { { name = "Bob" } }; m.instanceGroup = true end), "INSTANCE_CHAT")
end)

test("share picks raid, party and say outside an instance group", function()
    eq(shared(function(m) m.group = { { name = "Bob" } }; m.raid = true end), "RAID")
    eq(shared(function(m) m.group = { { name = "Bob" } } end), "PARTY")
    eq(shared(), "SAY")
end)

test("share without the instance constant or group functions behaves as before", function()
    eq(shared(battleground, nil, function() LE_PARTY_CATEGORY_INSTANCE = nil end), "RAID")
    eq(shared(battleground, nil, function() IsInGroup = nil end), "INSTANCE_CHAT")
    eq(shared(battleground, nil, function() IsInGroup, IsInRaid = nil, nil end), "SAY")
end)

test("an explicitly named channel beats the instance group", function()
    eq(shared(battleground, "share say"), "SAY")
    eq(shared(battleground, "share raid"), "RAID")
    eq(shared(nil, "share instance"), "INSTANCE_CHAT")
end)

test("help and the unknown channel message both name instance", function()
    boot()
    SlashCmdList.TACOSESH("help")
    ok(table.concat(mock.printed, "\n"):find("share [say|party|raid|instance|", 1, true))
    mock.printed = {}
    SlashCmdList.TACOSESH("share nowhere")
    ok(mock.printed[1]:find("instance", 1, true))
end)

-- /sesh

-- What the chat box would run for a typed command: the client's lists, then what it has
-- already imported.
local function handlers(command)
    local found = {}
    for key, fn in pairs(SlashCmdList) do
        local i = 1
        while _G["SLASH_" .. key .. i] do
            if _G["SLASH_" .. key .. i]:lower() == command then found[#found + 1] = fn end
            i = i + 1
        end
    end
    return found
end

local function other() end
local function register()
    SLASH_SESH1 = "/Sesh"
    SlashCmdList.SESH = other
end

local function helpText()
    mock.printed = {}
    SlashCmdList.TACOSESH("help")
    return table.concat(mock.printed, "\n")
end

test("a free /sesh is claimed and the help says so", function()
    local ns = boot()
    local found = handlers("/sesh")
    eq(#found, 1); eq(found[1], ns.HandleSlash)
    ok(helpText():find("/sesh works too", 1, true))
end)

test("/sesh registered before us is left alone", function()
    local ns = boot(register)
    local found = handlers("/sesh")
    eq(#found, 1); eq(found[1], other)
    eq(handlers("/taco")[1], ns.HandleSlash)
    ok(not helpText():find("/sesh", 1, true))
end)

test("/sesh registered after us, up to login, is left alone", function()
    local ns = boot(nil, { noLogin = true })
    register()
    FireEvent("PLAYER_LOGIN")
    FireEvent("PLAYER_ENTERING_WORLD", true, false)
    local found = handlers("/sesh")
    eq(#found, 1); eq(found[1], other)
    eq(handlers("/taco")[1], ns.HandleSlash)
    ok(not helpText():find("/sesh", 1, true))
end)

test("/sesh the client has already imported is left alone", function()
    boot(function() hash_SlashCmdList["/SESH"] = other end)
    eq(#handlers("/sesh"), 0)
end)

test("/sesh stays ours after a reload", function()
    boot()
    local ns = relog(0)
    local found = handlers("/sesh")
    eq(#found, 1); eq(found[1], ns.HandleSlash)
end)
