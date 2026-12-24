test("loads and creates the DB and character", function()
    local ns = boot()
    ok(ns.ready)
    eq(ns.playerKey, "Player-1")
    eq(TacoSeshDB.version, 2)
    eq(TacoSeshDB.settings.notableQuality, 2)
    eq(TacoSeshDB.settings.live.shown, true)
    ok(TacoSeshDB.characters["Player-1"])
    eq(ns.char, TacoSeshDB.characters["Player-1"])
end)

test("existing data is kept and missing settings filled", function()
    boot(function() TacoSeshDB = { version = 1, settings = { notableQuality = 3 }, characters = {} } end)
    eq(TacoSeshDB.settings.notableQuality, 3)
    eq(TacoSeshDB.settings.minimap.hide, false)
end)

test("an event the client lacks does not break loading", function()
    local ns = boot(function(m) m.missingEvents = { MAIL_SHOW = true } end)
    ok(ns.ready)
end)

test("callbacks fire with arguments", function()
    local ns = boot()
    local got
    ns:On("PING", function(a, b) got = a + b end)
    ns:Fire("PING", 2, 3)
    eq(got, 5)
end)

test("/taco and /sesh dispatch subcommands", function()
    local ns = boot()
    local seen = {}
    ns.slash.foo = function(rest) seen[#seen + 1] = rest end
    SlashCmdList.TACOSESH("foo bar baz")
    SlashCmdList.TACOSESH("FOO")
    eq(seen[1], "bar baz"); eq(seen[2], "")
end)

-- Up to 0.5.0 gold looted after a visit to the mailbox was saved as mail.
local function oldSave(m, current)
    local function stats(mail, loot, vendor) return { gold = { mail = mail, loot = loot, vendor = vendor or 0, quest = 0, other = 0, spent = 0 } } end
    m.db = { version = 1, characters = { ["Other-Realm"] = { current = current, sessions = { {
        start = 1, played = 100, stats = stats(1000, 50, 30),
        runs = {
            { name = "Blackrock Spire", kind = "dungeon", stats = stats(300, 5) },
            { name = "Alterac Valley", kind = "battleground", stats = stats(20, 0) },
            { name = "Zul'Farrak", kind = "dungeon", stats = stats(200, 0, 30) },
            { name = "Farming", kind = "manual", stats = stats(100, 0) },
        } } } } } }
    _G.TacoSeshDB = m.db
end

test("mail gold of saved instance runs becomes loot, once", function()
    local ns = boot(oldSave)
    local s = ns.db.characters["Other-Realm"].sessions[1]
    local function check()
        eq(s.runs[1].stats.gold.loot, 305); eq(s.runs[1].stats.gold.mail, 0)
        eq(s.runs[2].stats.gold.loot, 20); eq(s.runs[2].stats.gold.mail, 0)
        eq(s.runs[3].stats.gold.mail, 200, "a run with a trip to a vendor may have had real mail")
        eq(s.runs[4].stats.gold.mail, 100, "a manual run may have had real mail")
        eq(s.stats.gold.loot, 370); eq(s.stats.gold.mail, 680)
        eq(ns.Stats.NetGold(s.stats), 1080)
    end
    check()
    eq(ns.db.version, 2)
    ns:InitDB()
    check()
end)

test("the gold repair of a run that was left skips what came in after leaving", function()
    local function gold(mail, vendor) return { gold = { mail = mail, loot = 0, vendor = vendor or 0, quest = 0, other = 0, spent = 0 } } end
    local ns = boot(function(m)
        oldSave(m, { start = 1, played = 100, stats = gold(500), activeRun = 1,
            runs = { { name = "Blackrock Spire", kind = "dungeon", leftAt = 5, stats = gold(400, 70), statsAtLeave = gold(300) } } })
    end)
    local s = ns.db.characters["Other-Realm"].current
    eq(s.runs[1].stats.gold.loot, 300); eq(s.runs[1].stats.gold.mail, 100)
    eq(s.runs[1].statsAtLeave.gold.loot, 300); eq(s.runs[1].statsAtLeave.gold.mail, 0)
    eq(s.stats.gold.loot, 300); eq(s.stats.gold.mail, 200)
end)

test("the gold repair survives damaged saved data", function()
    local ns = boot(function()
        _G.TacoSeshDB = { version = 1, characters = { a = 5, b = { sessions = 3, current = 1 },
            c = { sessions = { 1, { runs = 2 }, { runs = { 7, { kind = "dungeon" }, { kind = "raid", stats = { gold = { mail = "x" } } } } } } } } }
    end)
    eq(ns.db.version, 2)
end)

test("the addon's icon is our own file: the same in the .toc and the code, and a 64x64 32-bit TGA", function()
    local ns = boot()
    local root = ADDON_FILES[1]:sub(1, -(#"Core.lua" + 1))
    local function read(path)
        local f = assert(io.open(root .. path, "rb"), "missing " .. path)
        local data = f:read("*a")
        f:close()
        return data
    end
    local listed = read("TacoSeshTracker.toc"):match("## IconTexture:%s*([^\r\n]+)")
    eq(listed, ns.ICON)
    local inside = ns.ICON:match("^Interface\\AddOns\\TacoSeshTracker\\(.+%.tga)$")
    ok(inside, "the icon isn't a .tga of the addon's own: " .. ns.ICON)
    local data = read((inside:gsub("\\", "/")))
    local function word(at) return data:byte(at) + 256 * data:byte(at + 1) end
    eq(data:byte(3), 2, "uncompressed true color")
    eq(word(13), 64, "width"); eq(word(15), 64, "height"); eq(data:byte(17), 32, "bits a pixel")
    eq(data:byte(18) % 16, 8, "alpha bits")
    ok(#data >= 18 + 64 * 64 * 4, "cut short")
end)
