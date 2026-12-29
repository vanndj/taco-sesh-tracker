-- The page under Options > AddOns, the key bindings, the addon menu entry and the first-run tip.

local function page()
    return mock.settings.byVariable
end

local function setting(key)
    local s = page()["TACOSESH_" .. key:upper()]
    ok(s, "no setting for " .. key)
    return s
end

local function initializerOf(key)
    for _, init in ipairs(mock.settings.initializers) do
        if init.setting == setting(key) then return init end
    end
end

local function menuItem(ns, text)
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do
        if item.text == text then return item end
    end
end

local function choice(item, text)
    for _, c in ipairs(item.choices) do
        if c.text == text then return c end
        for _, d in ipairs(c.choices or {}) do if d.text == text then return d end end
    end
end

-- Opens a dropdown's menu as the game would: { [label] = radio }.
local function dropdown(key)
    local radios = {}
    local function node()
        local n = {}
        function n:CreateRadio(label, isSelected, setSelected, data)
            local radio = { isSelected = function() return isSelected(data) end,
                pick = function() setSelected(data) end, enabled = true }
            function radio:SetEnabled(on) self.enabled = on end
            radios[label] = radio
            return radio
        end
        function n:CreateButton() return node() end
        return n
    end
    initializerOf(key).customMenuGenerator(nil, node())
    return radios
end

local function printed()
    return table.concat(mock.printed, "\n")
end

test("the page is registered under Options > AddOns", function()
    boot()
    eq(mock.settings.category.name, "Taco Sesh Tracker")
    eq(mock.settings.registered, mock.settings.category)
    for _, key in ipairs({ "liveShown", "locked", "compact", "scale", "hero", "theme", "minimap", "notableQuality", "showAuctionValue" }) do
        setting(key)
    end
    ok(table.concat(mock.settings.headers, "|"):find("This character", 1, true))
    ok(table.concat(mock.settings.headers, "|"):find("All characters", 1, true))
end)

test("theme sits under the per-character header, the rest above it", function()
    boot()
    local at = {}
    for i, init in ipairs(mock.settings.initializers) do
        if init.header then at[init.header] = i elseif init.setting then at[init.setting.variable] = i end
    end
    ok(at.TACOSESH_THEME > at["This character"])
    ok(at.TACOSESH_NOTABLEQUALITY < at["This character"])
end)

test("checkboxes read and write what the menu does", function()
    local ns = boot()
    local db = TacoSeshDB.settings

    setting("compact"):SetValue(true)
    eq(db.live.compact, true); ok(menuItem(ns, "Full view"))
    menuItem(ns, "Full view").func()
    eq(setting("compact"):GetValue(), false)

    setting("locked"):SetValue(true)
    eq(db.live.locked, true); ok(menuItem(ns, "Unlock position"))
    menuItem(ns, "Unlock position").func()
    eq(setting("locked"):GetValue(), false)

    setting("liveShown"):SetValue(false)
    eq(db.live.shown, false); eq(ns.LiveWindow.frame:IsShown(), false)
    SlashCmdList.TACOSESH("live")
    eq(setting("liveShown"):GetValue(), true)

    setting("minimap"):SetValue(false)
    eq(db.minimap.hide, true); eq(ns.MinimapButton.button:IsShown(), false)
    SlashCmdList.TACOSESH("minimap")
    eq(setting("minimap"):GetValue(), true); eq(ns.MinimapButton.button:IsShown(), true)
end)

test("size is a percentage from 60 to 150", function()
    local ns = boot()
    local options = initializerOf("scale").options
    eq(options.minValue, 60); eq(options.maxValue, 150)
    eq(setting("scale"):GetValue(), 100)
    setting("scale"):SetValue(130)
    eq(TacoSeshDB.settings.live.scale, 1.3); eq(ns.LiveWindow.frame:GetScale(), 1.3)
    menuItem(ns, "Reset size").func()
    eq(setting("scale"):GetValue(), 100)
end)

test("a size dragged to a fraction of a percent is left alone by the slider", function()
    local ns = boot()
    ns.LiveWindow:SetScale(1.234)
    eq(setting("scale"):GetValue(), 123)
    setting("scale"):SetValue(123)
    eq(TacoSeshDB.settings.live.scale, 1.234)
end)

test("big number follows the menu, greys what it can't show", function()
    local ns = boot()
    local radios = dropdown("hero")
    eq(radios.Honor.enabled, false); eq(radios.Gold.enabled, true)
    eq(radios.Automatic.isSelected(), true)
    radios.Gold.pick()
    eq(TacoSeshDB.settings.live.hero, "gold")
    eq(choice(menuItem(ns, "Big number"), "Gold").checked(), true)
    choice(menuItem(ns, "Big number"), "Automatic").func()
    eq(setting("hero"):GetValue(), "auto")

    TacoSeshDB.settings.live.hero = "honor" -- pinned, with nothing to show
    eq(setting("hero"):GetValue(), "auto")
    dropdown("hero").Automatic.pick()
    eq(TacoSeshDB.settings.live.hero, "auto")
end)

test("theme is this character's, chosen on the page or in the menu", function()
    local ns = boot()
    local themes = ns.Theme:List()
    local other = themes[2]
    dropdown("theme")[other.name].pick()
    eq(TacoSeshDB.charSettings["Player-1"].theme, other.key)
    eq(ns.Theme:ActiveKey(), other.key)
    eq(dropdown("theme")[other.name].isSelected(), true)
    ns.Theme:SetTheme("default")
    eq(setting("theme"):GetValue(), "default")
end)

test("lowest notable quality is saved and used for new loot", function()
    local ns = boot()
    eq(setting("notableQuality"):GetValue(), 2)
    setting("notableQuality"):SetValue(3)
    eq(TacoSeshDB.settings.notableQuality, 3)
    local link = "|cff1eff00|Hitem:1|h[Thing]|h|r"
    ns:Fire("LOOT", link, 1, 2)
    eq(#(ns.Session:Current().stats.loot.notable or {}), 0)
end)

test("an open page is told about changes made elsewhere", function()
    local ns = boot()
    local function told(key, change)
        mock.settings.notified = {}
        change()
        ok(mock.settings.notified["TACOSESH_" .. key:upper()], key .. " was not refreshed")
    end
    told("compact", function() ns.LiveWindow:SetCompact(true) end)
    told("locked", function() menuItem(ns, "Lock position").func() end)
    told("scale", function() ns.LiveWindow:SetScale(1.2) end)
    told("hero", function() choice(menuItem(ns, "Big number"), "Gold").func() end)
    told("liveShown", function() SlashCmdList.TACOSESH("live") end)
    told("minimap", function() SlashCmdList.TACOSESH("minimap") end)
    told("theme", function() ns.Theme:SetTheme(ns.Theme:List()[2].key) end)
end)

test("Add puts one more setting on the page, before or after it is built", function()
    local ns = boot()
    local value = false
    ns.Options:Add({ key = "extra", type = "checkbox", name = "Extra", default = false,
        get = function() return value end, set = function(v) value = v end })
    setting("extra"):SetValue(true)
    eq(value, true)

    mock.settings.notified = {}
    ns:Fire("SETTING_CHANGED", "extra")
    eq(mock.settings.notified.TACOSESH_EXTRA, true)
end)

test("an entry added while the addon loads is built with the rest", function()
    local ns = boot(nil, { noLogin = true })
    ns.Options:Add({ key = "early", type = "checkbox", name = "Early", default = false,
        get = function() return false end, set = function() end })
    FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD", true, false)
    setting("early")
end)

test("/taco settings and the older /taco options both open the page", function()
    boot()
    for i, command in ipairs({ "settings", "options" }) do
        SlashCmdList.TACOSESH(command)
        eq(mock.settings.opened[i], mock.settings.category:GetID(), command)
    end
end)

test("help lists /taco settings and not /taco options", function()
    boot()
    SlashCmdList.TACOSESH("help")
    ok(printed():find("/taco settings", 1, true))
    ok(not printed():find("/taco options", 1, true))
end)

test("the menu has Settings near the bottom", function()
    local ns = boot()
    local items = ns.LiveWindow:MenuItems()
    eq(items[#items - 1].text, "Settings")
    items[#items - 1].func()
    eq(#mock.settings.opened, 1)
end)

test("in combat the page waits for the fight to end", function()
    for _, command in ipairs({ "settings", "options" }) do
        boot()
        mock.combat = true
        SlashCmdList.TACOSESH(command); SlashCmdList.TACOSESH(command)
        eq(#mock.settings.opened, 0, command)
        ok(printed():find("combat", 1, true), command)
        mock.combat = false
        FireEvent("PLAYER_REGEN_ENABLED")
        eq(#mock.settings.opened, 1, command)
        FireEvent("PLAYER_REGEN_ENABLED")
        eq(#mock.settings.opened, 1, command)
    end
end)

test("without the settings functions the addon loads and says so", function()
    for _, missing in ipairs({ "all", "RegisterProxySetting", "CreateDropdown" }) do
        local ns = boot(function()
            if missing == "all" then Settings = nil else Settings[missing] = nil end
        end)
        ok(ns.LiveWindow.frame)
        SlashCmdList.TACOSESH("options")
        ok(printed():find("no settings page", 1, true), missing)
        ns.LiveWindow:SetCompact(true)
    end
end)

test("a settings function that fails leaves the addon working", function()
    local ns = boot(function() Settings.RegisterVerticalLayoutCategory = function() error("changed") end end)
    ok(ns.LiveWindow.frame)
    SlashCmdList.TACOSESH("options")
    ok(printed():find("no settings page", 1, true))
end)

test("key bindings have names and call their actions", function()
    local ns = boot()
    eq(BINDING_HEADER_TACOSESH, "Taco Sesh Tracker")
    for _, name in ipairs({ "HISTORY", "LIVE", "NEWSESSION" }) do
        ok(_G["BINDING_NAME_TACOSESH_" .. name], name)
    end
    TacoSesh_Binding("history"); eq(ns.History.frame:IsShown(), true)
    TacoSesh_Binding("history"); eq(ns.History.frame:IsShown(), false)
    TacoSesh_Binding("live"); eq(ns.LiveWindow.frame:IsShown(), false)
    TacoSesh_Binding("new"); eq(#ns.char.sessions, 1)
end)

test("a key pressed during the loading screen does nothing", function()
    local ns = boot(nil, { noLogin = true })
    TacoSesh_Binding("new")
    TacoSesh_OnAddonCompartmentClick("TacoSeshTracker", "LeftButton")
    eq(ns.char, nil)
end)

test("the addon menu entry opens History and the settings", function()
    local ns = boot()
    TacoSesh_OnAddonCompartmentClick("TacoSeshTracker", "LeftButton")
    eq(ns.History.frame:IsShown(), true)
    TacoSesh_OnAddonCompartmentClick("TacoSeshTracker", "RightButton")
    eq(#mock.settings.opened, 1)
    TacoSesh_OnAddonCompartmentEnter("TacoSeshTracker", UIParent)
    ok(table.concat(mock.tooltip, "\n"):find("Right-click: settings", 1, true))
    TacoSesh_OnAddonCompartmentLeave()
    eq(GameTooltip:IsShown(), false)
end)

local function tips()
    local n = 0
    for _, line in ipairs(mock.printed) do
        if line:find("right-click", 1, true) and line:find("History", 1, true) then n = n + 1 end
    end
    return n
end

test("a new player gets the tip once", function()
    boot()
    Tick(30)
    eq(tips(), 1)
    eq(TacoSeshDB.tip, "done")
    relog(0)
    Tick(30)
    eq(tips(), 1) -- printed still holds the first one
end)

test("a tip cut off by logging out comes at the next login", function()
    boot()
    relog(0)
    Tick(30)
    eq(tips(), 1)
end)

test("players with saved data never see the tip", function()
    boot(function()
        TacoSeshDB = { version = 2, characters = { ["Alt-Stormrage"] = { sessions = {} } } }
    end)
    Tick(30)
    eq(tips(), 0)
    eq(TacoSeshDB.tip, "done")
end)

local function fileText(name)
    local dir = ADDON_FILES[1]:match("^(.*[/\\])")
    local f = assert(io.open(dir .. name, "r"))
    local text = f:read("*a")
    f:close()
    return text
end

test("every binding in Bindings.xml has a name and runs", function()
    boot()
    local n = 0
    for name, body in fileText("Bindings.xml"):gmatch('<Binding name="([%u_]+)"[^>]*>(.-)</Binding>') do
        ok(_G["BINDING_NAME_" .. name], name)
        assert(loadstring(body))()
        n = n + 1
    end
    eq(n, 3)
end)

test("the .toc names the addon menu functions and leaves Bindings.xml to the client", function()
    boot()
    local toc = fileText("TacoSeshTracker.toc")
    local n = 0
    for name in toc:gmatch("## AddonCompartmentFunc[%a]*: ([%w_]+)") do
        eq(type(_G[name]), "function", name)
        n = n + 1
    end
    eq(n, 3)
    ok(not toc:find("Bindings.xml", 1, true))
end)

test("the page can be opened before the world has appeared", function()
    boot(nil, { noWorld = true })
    SlashCmdList.TACOSESH("options")
    eq(#mock.settings.opened, 1)
end)

test("a control is not told back what was just picked on it", function()
    boot()
    for _, key in ipairs({ "liveShown", "locked", "compact", "minimap" }) do
        mock.settings.notified = {}
        setting(key):SetValue(not setting(key):GetValue())
        ok(not mock.settings.notified["TACOSESH_" .. key:upper()], key)
    end
end)

test("a new session refreshes the big number on an open page", function()
    boot()
    mock.settings.notified = {}
    SlashCmdList.TACOSESH("new")
    eq(mock.settings.notified.TACOSESH_HERO, true)
end)

test("a page that failed to register is not tried again", function()
    local calls = 0
    boot(function()
        Settings.RegisterAddOnCategory = function() calls = calls + 1; error("changed") end
    end)
    SlashCmdList.TACOSESH("options"); SlashCmdList.TACOSESH("options")
    eq(calls, 1)
end)

test("each dropdown gives the game its list of choices", function()
    boot()
    for key, count in pairs({ hero = 6, notableQuality = 5, theme = 2 }) do
        local data = initializerOf(key).options()
        ok(#data >= count, key)
        ok(data[1].label, key)
    end
end)

test("a new session starts with every big number pinned, however it is started", function()
    local ways = {
        { "/taco new", function() SlashCmdList.TACOSESH("new") end },
        { "the menu", function(ns) menuItem(ns, "New session").func() end },
        { "the key binding", function() TacoSesh_Binding("new") end },
    }
    local after = { auto = "auto", xp = "xp", gold = "gold", honor = "auto", rep = "auto", farm = "farm", auction = "auction" }
    local function auctionator() -- for the auction choice
        _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 100 end } } }
    end
    for _, pin in ipairs(boot().LiveWindow.HERO_CHOICES) do
        for _, way in ipairs(ways) do
            local what = pin.key .. ", " .. way[1]
            local ns = boot(auctionator)
            ns:Fire("HONOR", 10); ns:Fire("REP", 529, "Argent Dawn", 50); ns:Fire("GOLD", "loot", 500)
            ns.LiveWindow:SetHero(pin.key)
            eq(setting("hero"):GetValue(), pin.key, what)
            ns.History:Toggle() -- an open window follows too
            local old = ns.Session:Current()
            Tick(5)
            way[2](ns)
            local new = ns.Session:Current()
            ok(new and new ~= old, what .. ": no session is running")
            eq(#ns.char.sessions, 1, what)
            eq(setting("hero"):GetValue(), after[pin.key], what)
            eq(TacoSeshDB.settings.live.hero, pin.key, what)
            ns:Fire("HONOR", 3)
            eq(new.stats.honor, 3, what .. ": nothing is recorded")
            ok(dropdown("hero").Automatic, what)
        end
    end
end)

test("the big number choices can be asked for with no session", function()
    local ns = boot()
    ns.char.current = nil
    for _, key in ipairs({ "honor", "rep", "farm" }) do
        eq(ns.LiveWindow:PinUsable(key, nil), false, key)
        TacoSeshDB.settings.live.hero = key
        eq(setting("hero"):GetValue(), "auto", key)
    end
    eq(dropdown("hero").Honor.enabled, false)
    eq(dropdown("hero").Gold.enabled, true)
end)
