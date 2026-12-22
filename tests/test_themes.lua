-- Themes: the default theme against the literals the UI used before themes, fallback, the
-- per-character choice, restyling on a switch, and the menu.

-- Every style the UI files used to write out, as they wrote it, with the theme path that now
-- holds it. Colors are compared as the r, g, b, a the game is given.
local OLD = {
    -- UI/Widgets.lua
    { "controls.highlight", { "ffffff", 0.12 } },     -- W.Button: W.Highlight(b, "ffffff", 0.12, 1)
    { "controls.arrow", "ffc45c" },                   -- W.Triangle: hex or W.AMBER
    { "controls.scrollTrack", "0a1410" },             -- W.List track
    { "controls.scrollThumb", "a5713a" },             -- W.List thumb
    { "text.tipTitle", { 1, 1, 1 } },                 -- GameTooltip:AddLine(lines[1], 1, 1, 1)
    { "text.tipLine", { 0.8, 0.8, 0.8 } },            -- GameTooltip:AddLine(lines[i], 0.8, 0.8, 0.8, true)
    -- UI/LiveWindow.lua
    { "semantic.positive", "1eff00" },                -- GREEN = "|cff1eff00"
    { "semantic.negative", "ff7f7f" },                -- RED = "|cffff7f7f"
    { "text.liveMuted", "8c8c8c" },                   -- GREY = "|cff8c8c8c"
    { "semantic.partial", "ffd100" },                 -- YELLOW = "|cffffd100"
    { "semantic.capLive", "ffb84d" },                 -- AMBER = "|cffffb84d"
    { "semantic.maxed", "7dffd0" },                   -- TEAL = "|cff7dffd0"
    { "bars.xp", { 0.58, 0, 0.55 } },                 -- XP_COLOR
    { "bars.honor", { 0.64, 0.14, 0.12 } },           -- HONOR_COLOR
    { "bars.honorCapped", { 0.72, 0.42, 0 } },        -- CAP_COLOR
    { "bars.standing", { 0, 0.6, 0.1 } },             -- standing color fallback (also LiveTooltip)
    { "frame.liveBackground", { 0, 0, 0, 0.7 } },     -- SetBackdropColor(0, 0, 0, 0.7)
    { "frame.liveBorder", { 1, 0.7, 0.3, 0.8 } },     -- SetBackdropBorderColor(1, 0.7, 0.3, 0.8)
    { "text.liveHeader", { 1, 0.7, 0.3 } },           -- lines.header
    { "card.runBadge", { 0.24, 0.6, 0.8, 0.22 } },    -- badge tint
    { "text.runName", { 0.6, 0.9, 1 } },              -- lines.run, lines.runTime
    { "controls.badgeArrow", "99e6ff" },              -- foldOpen / foldClosed
    { "text.hero", { 1, 1, 1 } },                     -- bigNumber
    { "bars.edge", { 1, 0.82, 0, 0.3 } },             -- progressBar edge
    { "bars.background", { 0, 0, 0, 0.7 } },          -- progressBar bg
    { "frame.liveDivider", { 1, 0.82, 0, 0.22 } },    -- divider
    { "controls.compactArrow", "ffb84d" },            -- compact button triangles
    -- UI/BossList.lua
    { "semantic.bossAlive", "f6f0df" }, { "semantic.bossDead", "8f988f" },
    { "semantic.bossRare", "c9d6e6" }, { "semantic.bossDeadRare", "8794a3" },
    { "card.tagFill", "10151b" }, { "card.tagEdge", "8fa3ba" }, { "text.tag", "d6e2f0" },
    { "text.bossTime", "9c9c9c" }, { "controls.foldArrow", "9c9c9c" }, { "text.wingHeading", "ffc45c" },
    { "semantic.bossDot", { 0.91, 0.29, 0.23 } },
    -- UI/History.lua
    { "frame.boardEdge", "d69a4c" }, { "frame.boardWood", "7a4a22" }, { "frame.board", "12201b" },
    { "controls.dropdownFill", "0c0906" }, { "controls.dropdownBorder", "8a6231" },
    { "text.title", "ffc45c" },                       -- W.AMBER titles
    { "controls.tabFill", "1a2d26" }, { "controls.tabBorder", "2c463b" },
    { "controls.tabHighlight", { "ffffff", 0.08 } },
    { "controls.tabActiveFill", "2a4a3c" }, { "controls.tabActiveBorder", "ffc45c" },
    { "text.label", "bcd0c4" }, { "text.labelActive", "ffc45c" },
    { "controls.deleteText", "9db3a7" }, { "controls.deleteHover", "ff9a8a" },
    { "controls.shareFill", "b9651b" }, { "controls.shareBorder", "ffc45c" },
    { "text.menuActive", "ffc45c" }, { "text.menuItem", "ffffff" }, { "text.value", "ffffff" },
    { "text.muted", "9db3a7" },                       -- W.GREY and HistoryData GREY
    -- UI/HistoryChart.lua
    { "controls.segmentFill", "12201b" }, { "controls.segmentBorder", "3d5a4d" },
    { "controls.segmentActive", "35604d" }, { "controls.segmentText", "9db3a7" },
    { "controls.segmentTextActive", "ffffff" },
    { "bars.loss", { 0.82, 0.22, 0.17 } },            -- LOSS
    { "bars.selected", { "ffc45c", 0.16 } },          -- W.Solid(bar, "BACKGROUND", W.AMBER, 0.16)
    { "bars.hover", { "ffffff", 0.07 } },
    { "bars.breakMark", "12201b" },
    { "bars.usualLine", { "f6f0df", 0.6 } },          -- W.Solid(line, "OVERLAY", W.WHITE, 0.6)
    { "bars.dayTick", "3d5a4d" }, { "bars.baseline", "5d7a6c" }, { "bars.pointer", "ffc45c" },
    -- UI/HistoryDetails.lua
    { "card.rule", "3d5a4d" }, { "text.heading", "ffd100" }, { "text.detailTitle", "ffc45c" }, { "card.rowActive", "2a4a3c" },
    { "card.rowHover", { "ffffff", 0.08 } }, { "text.body", "f6f0df" },
    { "controls.factionOn", "3fae5a" }, { "controls.factionOff", "35604d" },
    { "card.run", "234034" }, { "card.runActive", "35604d" }, { "card.runHover", { "ffffff", 0.1 } },
    { "text.runLink", "99e6ff" },
    -- UI/LiveTooltip.lua
    { "text.liveTipTitle", "ffc45c" }, { "text.liveTipHeading", "bcd0c4" },
    { "card.fill", "1a2d26" }, { "card.border", "2c463b" }, { "card.iconEdge", "000000" },
    { "bars.track", "0a1410" }, { "semantic.cap", "ffc45c" },
    { "bars.tipXp", { 0.65, 0.31, 0.82 } },           -- PURPLE
    { "bars.tipHonor", { 0.81, 0.27, 0.23 } },        -- HONOR_RED
    -- UI/MinimapButton.lua
    { "text.tipText", { 1, 1, 1 } }, { "text.tipHint", { 0.7, 0.7, 0.7 } },
    -- HistoryData.lua: PARTS
    { "bars.parts.xp.1", { 0.84, 0.50, 0.82 } }, { "bars.parts.xp.2", { 0.64, 0.20, 0.61 } },
    { "bars.parts.xp.3", { 0.39, 0.19, 0.42 } }, { "bars.parts.honor.1", { 0.82, 0.28, 0.23 } },
    { "bars.parts.gold.1", { 0.94, 0.75, 0.29 } }, { "bars.parts.gold.2", { 0.73, 0.51, 0.13 } },
    { "bars.parts.gold.3", { 0.45, 0.33, 0.10 } }, { "bars.parts.rep.1", { 0.25, 0.68, 0.35 } },
    { "bars.parts.loot.1", { 0.37, 0.58, 0.78 } }, { "bars.parts.jumps.1", { 0.30, 0.72, 0.68 } },
    -- Core.lua
    { "text.chatPrefix", "ffb347" },                  -- "|cffffb347Taco Sesh:|r"
}

-- Styles that aren't colors, compared as they are.
local OLD_VALUES = {
    { "text.fonts.body", "GameFontHighlight" }, { "text.fonts.small", "GameFontHighlightSmall" },
    { "text.fonts.medium", "GameFontHighlightMedium" }, { "text.fonts.large", "GameFontHighlightLarge" },
    { "text.fonts.title", "GameFontNormalLarge" }, { "text.fonts.live", "GameFontHighlightSmall" },
    { "text.fonts.liveMuted", "GameFontDisableSmall" }, { "text.fonts.hero", "NumberFontNormalLarge" },
    { "text.heroFlags", "OUTLINE" },
    { "frame.liveBackdrop.bgFile", "Interface\\ChatFrame\\ChatFrameBackground" },
    { "frame.liveBackdrop.edgeFile", "Interface\\Tooltips\\UI-Tooltip-Border" },
    { "frame.liveBackdrop.tile", true }, { "frame.liveBackdrop.tileSize", 16 }, { "frame.liveBackdrop.edgeSize", 12 },
    { "frame.liveBackdrop.insets.left", 3 }, { "frame.liveBackdrop.insets.right", 3 },
    { "frame.liveBackdrop.insets.top", 3 }, { "frame.liveBackdrop.insets.bottom", 3 },
    { "bars.texture", "Interface\\TargetingFrame\\UI-StatusBar" },
    { "bars.alpha.normal", 0.72 }, { "bars.alpha.selected", 1 }, { "bars.alpha.short", 0.4 },
    { "bars.alpha.shortSelected", 0.75 },
    { "controls.disabledAlpha", 0.45 }, { "controls.dimAlpha", 0.35 },
    { "chrome.iconCrop.1", 0.08 }, { "chrome.iconCrop.2", 0.92 }, { "chrome.iconCrop.3", 0.08 }, { "chrome.iconCrop.4", 0.92 },
    { "chrome.icons.xp", "XP_Icon" }, { "chrome.icons.gold", "INV_Misc_Coin_01" },
    { "chrome.icons.rep", "Achievement_Reputation_01" }, { "chrome.icons.loot", "INV_Misc_Bag_08" },
    { "chrome.icons.jumps", "Spell_Magic_FeatherFall" }, { "chrome.icons.clock", "INV_Misc_PocketWatch_01" },
    { "chrome.icons.kills", "INV_Sword_04" },
    { "chrome.runIcons.dungeon", "INV_Misc_Key_10" }, { "chrome.runIcons.raid", "INV_Misc_Head_Dragon_01" },
    { "chrome.runIcons.manual", "INV_Misc_PocketWatch_01" },
    { "chrome.pinAtlas", "Waypoint-MapPin-Tracked" },
    { "chrome.gripNormal", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up" },
    { "chrome.gripPushed", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down" },
    { "chrome.gripHighlight", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight" },
    { "chrome.bossKilled", "Interface\\RaidFrame\\ReadyCheck-Ready" },
    { "chrome.bossRareAtlas", "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" },
    { "chrome.bossDotMask", "Interface\\CharacterFrame\\TempPortraitAlphaMask" },
    { "chrome.minimapHighlight", "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight" },
    { "chrome.minimapBackground", "Interface\\Minimap\\UI-Minimap-Background" },
    { "chrome.minimapBorder", "Interface\\Minimap\\MiniMap-TrackingBorder" },
}

local function hexRGBA(hex, a)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a or 1
end

local function oldRGBA(v)
    if type(v) == "string" then return hexRGBA(v) end
    if type(v[1]) == "string" then return hexRGBA(v[1], v[2]) end
    return v[1], v[2], v[3], v[4] or 1
end

local function close(a, b) return math.abs(a - b) < 1e-9 end

local function same(color, expected, msg)
    for i = 1, #expected do ok(close(color[i], expected[i]), msg .. ": " .. table.concat(color, ",")) end
end

-- The class themes: key, name, the class color as the game gives it, and the title tint.
local CLASSES = {
    { "druid", "Druid", "ff7c0a", "ffb778" }, { "hunter", "Hunter", "aad372", "d0e7b1" },
    { "mage", "Mage", "3fc7eb", "95e0f4" }, { "paladin", "Paladin", "f48cba", "f9c0d9" },
    { "priest", "Priest", "ffffff", "ffffff" }, { "rogue", "Rogue", "fff468", "fff9ac" },
    { "shaman", "Shaman", "0070dd", "8cbff0" }, { "warlock", "Warlock", "8788ee", "bdbef6" },
    { "warrior", "Warrior", "c69b6d", "e0c8af" },
}

local TEST_THEME = {
    name = "Test",
    frame = { liveBackground = { 0.1, 0.2, 0.3, 0.4 } },
    text = { liveHeader = "00ff00", runLink = "ff00ff", fonts = { small = "TestFont" } },
    controls = { dropdownFill = "445566" },
    card = { runBadge = 42, run = "112233" }, -- runBadge is not a color: it falls back
}

---------------------------------------------------------------------------
test("the default theme holds the old literals", function()
    local ns = boot()
    local T = ns.Theme
    eq(T:ActiveKey(), "default")
    for _, e in ipairs(OLD) do
        local r, g, b, a = T:Color(e[1])
        local er, eg, eb, ea = oldRGBA(e[2])
        ok(close(r, er) and close(g, eg) and close(b, eb) and close(a, ea), e[1] .. " differs from the old literal")
        if type(e[2]) == "string" then eq(T:Code(e[1]), "|cff" .. e[2], e[1]) end
    end
    for _, e in ipairs(OLD_VALUES) do eq(T:Get(e[1]), e[2], e[1]) end
end)

test("every theme path the code reads exists in the default theme", function()
    local ns = boot()
    local GROUPS = { frame = true, card = true, text = true, semantic = true, bars = true, controls = true, chrome = true }
    local checked = 0
    for i = 1, #ADDON_FILES do
        local f = assert(io.open(ADDON_FILES[i], "r"))
        local src = f:read("*a")
        f:close()
        if not ADDON_FILES[i]:find("Themes%.lua$") then
            for path in src:gmatch('"([%a][%w]*%.[%w%.]*)"') do
                local group = path:match("^(%a+)%.")
                if GROUPS[group] and not path:find("%.$") then
                    ok(ns.Themes.default and ns.Theme:Get(path) ~= nil, ADDON_FILES[i] .. " reads " .. path .. ", not in the default theme")
                    checked = checked + 1
                end
            end
            -- Font keys: W.Text(parent, "key" ...) and the live window's text(parent, "key" ...).
            for key in src:gmatch('Text%([^,()]+,%s*"(%a+)"') do
                ok(ns.Themes.default.text.fonts[key] ~= nil, ADDON_FILES[i] .. " uses font " .. key)
            end
            for key in src:gmatch('text%([^,()]+,%s*"(%a+)"') do
                ok(ns.Themes.default.text.fonts[key] ~= nil, ADDON_FILES[i] .. " uses font " .. key)
            end
        end
    end
    ok(checked > 100, "found " .. checked .. " paths")
end)

test("the live window is drawn as before", function()
    local ns = boot()
    local LW = ns.LiveWindow
    local f = LW.frame
    same(f._backdropColor, { 0, 0, 0, 0.7 }, "backdrop")
    same(f._backdropBorder, { 1, 0.7, 0.3, 0.8 }, "border")
    eq(f._backdrop.edgeSize, 12); eq(f._backdrop.insets.left, 3); eq(f._backdrop.tile, true)
    same(LW.lines.header._textColor, { 1, 0.7, 0.3 }, "header")
    eq(LW.lines.header._template, "GameFontHighlightSmall")
    eq(LW.lines.hero._template, "NumberFontNormalLarge"); eq(LW.lines.hero._fontSize, 20); eq(LW.lines.hero._fontFlags, "OUTLINE")
    eq(LW.lines.compactRight._template, "GameFontDisableSmall")
    eq(LW.bar._barTexture, "Interface\\TargetingFrame\\UI-StatusBar")
    same(LW.divider._color, { 1, 0.82, 0, 0.22 }, "divider")
    ok(LW.lines.time:GetText():find("|TInterface\\Icons\\INV_Misc_PocketWatch_01:12:12:0:0:64:64:5:59:5:59|t ", 1, true))
end)

---------------------------------------------------------------------------
test("a missing key, an unknown theme and an unset choice all give the default", function()
    local ns = boot()
    local T = ns.Theme
    eq(T:SavedKey(), nil); eq(T:ActiveKey(), "default")
    TacoSeshThemes.test = TEST_THEME
    eq(T:SetTheme("test"), true); eq(T:ActiveKey(), "test")
    eq(T:Code("text.liveHeader"), "|cff00ff00")
    eq(T:Code("text.title"), "|cffffc45c")                     -- left out: the default's
    same({ T:Color("card.runBadge") }, { 0.24, 0.6, 0.8, 0.22 }, "broken value")
    eq(T:Get("text.fonts.body"), "GameFontHighlight")         -- a partial fonts table
    eq(T:Get("no.such.key"), nil)
    same({ T:Color("no.such.key") }, { 1, 1, 1, 1 }, "missing everywhere")
    eq(T:Table("frame.liveBackdrop").edgeSize, 12)
    eq(T:SetTheme("nonsense"), false); eq(T:ActiveKey(), "test")
    TacoSeshThemes.test = nil                                  -- the theme went away
    eq(T:ActiveKey(), "default")
    same({ T:Color("text.liveHeader") }, { 1, 0.7, 0.3 }, "back to default")
end)

test("a saved theme that no longer exists falls back to the default", function()
    local ns = boot(function()
        TacoSeshDB = { charSettings = { ["Player-1"] = { theme = "gone" } } }
    end)
    eq(ns.Theme:ActiveKey(), "default")
    eq(TacoSeshDB.charSettings["Player-1"].theme, "gone") -- kept, in case it comes back
    same(ns.LiveWindow.lines.header._textColor, { 1, 0.7, 0.3 }, "header")
end)

test("the theme is saved per character, by GUID", function()
    local ns = boot()
    TacoSeshThemes.test = TEST_THEME
    ns.Theme:SetTheme("test")
    eq(TacoSeshDB.charSettings["Player-1"].theme, "test")
    for key in pairs(TacoSeshDB.charSettings) do ok(key:find("^Player%-"), "keyed by GUID: " .. key) end
    ns = relog(0)
    eq(ns.Theme:ActiveKey(), "test")
    same(ns.LiveWindow.frame._backdropColor, { 0.1, 0.2, 0.3, 0.4 }, "made in the saved theme")
    same(ns.LiveWindow.lines.header._textColor, { 0, 1, 0 }, "header")
    -- Another character on the same account keeps the default.
    mock.playerGUID = "Player-2"
    ns = relog(0)
    eq(ns.Theme:ActiveKey(), "default")
    same(ns.LiveWindow.lines.header._textColor, { 1, 0.7, 0.3 }, "header")
    TacoSeshThemes.test = nil
end)

test("SetTheme restyles open frames and rows made afterwards", function()
    local ns = boot()
    _G.TestFont, _G.GameFontHighlightSmall = { font = "test" }, { font = "small" }
    TacoSeshThemes.test = TEST_THEME
    local LW, H, W = ns.LiveWindow, ns.History, ns.Widgets
    ns.Session:StartRun("The Deadmines", "dungeon"); ns.Session:StopRun()
    H:Toggle()
    local fired = {}
    ns:On("THEME_CHANGED", function(key) fired[#fired + 1] = key end)

    ns.Theme:SetTheme("test")
    eq(table.concat(fired, ","), "test")
    same(LW.frame._backdropColor, { 0.1, 0.2, 0.3, 0.4 }, "open window's backdrop")
    same(LW.frame._backdropBorder, { 1, 0.7, 0.3, 0.8 }, "left out: default border")
    same(LW.lines.header._textColor, { 0, 1, 0 }, "open window's header")
    same(H.charButton.fill._color, { 0x44 / 255, 0x55 / 255, 0x66 / 255, 1 }, "history dropdown")
    eq(H.tabs.xp.extra._fontObject, _G.TestFont)               -- small font swapped
    eq(rawget(LW.lines.hero, "_fontObject"), nil)                       -- its font didn't change
    eq(LW.lines.hero._fontSize, 20); eq(LW.lines.hero._fontFlags, "OUTLINE")
    -- Rows drawn after the switch use it.
    local card
    for _, r in ipairs(H.runs.rows) do if r:IsShown() and r.item and r.item.entry then card = r end end
    ok(card, "a run card")
    same(card.label._textColor, { 1, 0, 1 }, "run card")
    same(card.bg._color, { 0x11 / 255, 0x22 / 255, 0x33 / 255, 1 }, "run card fill")
    -- Text and boxes made after the switch.
    local fs = W.Text(UIParent, "small", "text.liveHeader")
    eq(fs._template, "TestFont"); same(fs._textColor, { 0, 1, 0 }, "new text")
    local b = W.Button(UIParent, 10, 10, "x", "controls.dropdownFill", "controls.dropdownBorder")
    same(b.fill._color, { 0x44 / 255, 0x55 / 255, 0x66 / 255, 1 }, "new button")

    -- And back.
    ns.Theme:SetTheme("default")
    same(LW.lines.header._textColor, { 1, 0.7, 0.3 }, "header again")
    same(fs._textColor, { 1, 0.7, 0.3 }, "new text again")
    eq(fs._fontObject, _G.GameFontHighlightSmall)
    TacoSeshThemes.test = nil
end)

test("boss rows made after a switch use the theme", function()
    local ns = boot()
    TacoSeshThemes.test = { name = "Test", semantic = { bossAlive = "ff0000" } }
    ns.Theme:SetTheme("test")
    local row = ns.BossList.rows[1]
    ok(row == nil, "no rows yet")
    ns.BossList:Draw(UIParent, { groups = { { rows = { { name = "Boss" } } } } }, 0, 0, 200)
    same(ns.BossList.rows[1].name._textColor, { 1, 0, 0 }, "alive boss")
    TacoSeshThemes.test = nil
end)

---------------------------------------------------------------------------
local LOOKS = { { "default", "Default" }, { "forever", "Forever" }, { "blizzard", "Blizzard" },
    { "classic", "Classic" }, { "alliance", "Alliance" }, { "horde", "Horde" } }

local function themeChoices(ns)
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do if item.text == "Theme" then return item.choices end end
end

test("the right-click menu nests the class themes under Classes, and checks the one in use", function()
    local ns = boot()
    TacoSeshThemes.test = { name = "Test" }
    local choices = themeChoices(ns)
    ok(choices, "a Theme submenu")
    eq(#choices, 8); eq(choices[1].text, "Default"); eq(choices[7].text, "Test"); eq(choices[8].text, "Classes")
    local classes = choices[8].choices
    eq(#classes, 9); eq(classes[3].text, "Mage")
    eq(choices[1].checked(), true); eq(classes[3].checked(), false)
    classes[3].func()
    eq(ns.Theme:ActiveKey(), "mage")
    eq(choices[1].checked(), false); eq(classes[3].checked(), true)

    -- MenuUtil: radios in Theme, and a button in it that opens the class radios.
    local radios = {}
    local function entry(label)
        return {
            CreateRadio = function(_, text, isSelected) radios[#radios + 1] = label .. "/" .. text .. (isSelected() and "*" or "")
                return { SetEnabled = function() end }
            end,
            CreateButton = function(_, text) return entry(label .. "/" .. text) end,
        }
    end
    MenuUtil = { CreateContextMenu = function(_, build)
        local root = { CreateTitle = function() end }
        function root:CreateButton(text) return entry(text) end
        build(nil, root)
    end }
    ns.LiveWindow:OpenMenu({})
    local shown = {}
    for _, r in ipairs(radios) do if r:find("^Theme/") then shown[#shown + 1] = r end end
    eq(table.concat(shown, ","), "Theme/Default,Theme/Forever,Theme/Blizzard,Theme/Classic,Theme/Alliance,Theme/Horde,Theme/Test,"
        .. "Theme/Classes/Druid,Theme/Classes/Hunter,Theme/Classes/Mage*,Theme/Classes/Paladin,Theme/Classes/Priest,"
        .. "Theme/Classes/Rogue,Theme/Classes/Shaman,Theme/Classes/Warlock,Theme/Classes/Warrior")

    -- An older client: a fly-out entry holding the class themes.
    MenuUtil = nil
    local menu
    EasyMenu = function(m) menu = m end
    ns.LiveWindow:OpenMenu({})
    local flat, sub = {}, nil
    for _, m in ipairs(menu) do
        if m.text:find("^Theme") then flat[#flat + 1] = m.text end
        if m.hasArrow then sub = m end
    end
    eq(table.concat(flat, ","), "Theme: Default,Theme: Forever,Theme: Blizzard,Theme: Classic,Theme: Alliance,Theme: Horde,Theme: Test,Theme: Classes")
    ok(sub and sub.notCheckable, "a fly-out")
    eq(sub.text, "Theme: Classes"); eq(#sub.menuList, 9)
    eq(sub.menuList[3].text, "Mage"); eq(sub.menuList[3].checked, true); eq(sub.menuList[1].checked, false)
    sub.menuList[1].func()
    eq(ns.Theme:ActiveKey(), "druid")
    EasyMenu = nil
    TacoSeshThemes.test = nil
end)

test("every theme is registered, and the Theme menu offers each", function()
    local ns = boot()
    local list = ns.Theme:List()
    eq(#list, #LOOKS + #CLASSES)
    local choices = themeChoices(ns)
    eq(#choices, #LOOKS + 1)
    local classes = choices[#choices].choices
    eq(#classes, #CLASSES)
    local function offers(i, choice, key, name)
        eq(list[i].key, key); eq(list[i].name, name); eq(choice.text, name)
        choice.func()
        eq(ns.Theme:ActiveKey(), key)
    end
    for i, w in ipairs(LOOKS) do offers(i, choices[i], w[1], w[2]) end
    for i, c in ipairs(CLASSES) do offers(#LOOKS + i, classes[i], c[1], c[2]) end
end)

test("a theme group that isn't a string is ignored", function()
    local ns = boot()
    TacoSeshThemes.test = { name = "Test", group = {} }
    eq(themeChoices(ns)[7].text, "Test")
    TacoSeshThemes.test = nil
end)

-- The keys of TM:List(), joined.
local ORDERED = "default,forever,blizzard,classic,alliance,horde"
local CLASS_KEYS = "druid,hunter,mage,paladin,priest,rogue,shaman,warlock,warrior"
local function listed(ns)
    local keys = {}
    for i, entry in ipairs(ns.Theme:List()) do keys[i] = entry.key end
    return table.concat(keys, ",")
end

test("the menu lists themes by their order, Alliance beside Horde", function()
    local ns = boot()
    eq(listed(ns), ORDERED .. "," .. CLASS_KEYS)
    ok(listed(ns):find("alliance,horde", 1, true), "Alliance then Horde")
end)

test("themes without an order follow the ordered ones, by name then key", function()
    local ns = boot()
    TacoSeshThemes.zed = { name = "Aardvark" }
    TacoSeshThemes.bbb = { name = "Same" }
    TacoSeshThemes.aaa = { name = "Same" }
    eq(listed(ns), ORDERED .. ",zed,druid,hunter,mage,paladin,priest,rogue,aaa,bbb,shaman,warlock,warrior")
    TacoSeshThemes.zed, TacoSeshThemes.aaa, TacoSeshThemes.bbb = nil, nil, nil
end)

test("an order that isn't a number is ignored", function()
    local ns = boot()
    TacoSeshThemes.aaa = { name = "Aardvark", order = "1" }
    TacoSeshThemes.bbb = { name = "Badger", order = {} }
    eq(listed(ns), ORDERED .. ",aaa,bbb," .. CLASS_KEYS)
    TacoSeshThemes.aaa, TacoSeshThemes.bbb = nil, nil
end)

test("Default stays first even when another theme has order 0", function()
    local ns = boot()
    TacoSeshThemes.zero = { name = "Zero", order = 0 }
    eq(listed(ns), "default,zero,forever,blizzard,classic,alliance,horde," .. CLASS_KEYS)
    TacoSeshThemes.zero = nil
end)

-- The form of a theme value: a hex string, { r, g, b(, a) }, { "rrggbb", a }, or a plain type.
local function form(v)
    if type(v) == "string" then return v:match("^%x%x%x%x%x%x$") and "hex" or "string" end
    if type(v) ~= "table" then return type(v) end
    if type(v[1]) == "string" then return "hexalpha" .. #v end
    if type(v[1]) == "number" then return "numbers" .. #v end
    return "group"
end

local WALKED = { "forever", "blizzard", "classic", "alliance", "horde" }
for _, class in ipairs(CLASSES) do WALKED[#WALKED + 1] = class[1] end

for _, key in ipairs(WALKED) do
test("every " .. key .. " value sits on a default path, in the default's form", function()
    local ns = boot()
    local count = 0
    local function walk(over, base, path)
        for k, v in pairs(over) do
            local at = path .. tostring(k)
            ok(base[k] ~= nil, at .. " is not in the default theme")
            if base[k] == false then -- optional art, which the default leaves off
                ok(type(v) == "table", at .. " art")
                if k == "topBand" then
                    ok(ns.Theme.RGBA(v.from) and ns.Theme.RGBA(v.to), at .. " colors")
                    ok(type(v.height) == "number" and type(v.inset) == "number", at .. " size")
                elseif k == "compactArt" then
                    for _, f in ipairs({ "collapse", "expand" }) do ok(type(v[f]) == "string", at .. " " .. f) end
                elseif type(v) == "table" and k ~= "highlight" and k ~= "alpha" then
                    ok(type(v.parts) == "table" and #v.parts > 0, at .. " parts")
                end
                count = count + 1
            else
                -- A color may add an alpha to the default's plain hex.
                local f = form(v)
                if f == "hexalpha2" and form(base[k]) == "hex" then f = "hex" end
                eq(f, form(base[k]), at)
                if form(v) == "group" then
                    walk(v, base[k], at .. ".")
                elseif at ~= "name" then
                    count = count + 1
                    if type(v) == "table" then
                        if type(v[1]) == "string" then ok(v[1]:match("^%x%x%x%x%x%x$"), at .. " hex") end
                        for _, n in ipairs(v) do ok(type(n) == "string" or (n >= 0 and n <= 1), at .. " out of range") end
                    end
                end
            end
        end
    end
    ns.Themes[key].order, ns.Themes[key].group = nil, nil -- the menu position, not a style
    walk(ns.Themes[key], ns.Themes.default, "")
    ok(count > 40, "found " .. count .. " values")
end)
end

test("Forever holds the chosen colors", function()
    local ns = boot()
    local WANT = {
        ["110f0c"] = "frame.board card.tagFill bars.breakMark",
        ["8a6231"] = "frame.boardWood controls.dropdownBorder controls.shareFill",
        ["c9a063"] = "frame.boardEdge",
        ["1a1510"] = "card.fill card.run controls.tabFill controls.segmentFill",
        ["6b4c26"] = "card.border card.rule controls.tabBorder controls.segmentBorder controls.factionOff bars.baseline bars.dayTick",
        ["3a2a18"] = "card.runActive card.rowActive controls.tabActiveFill controls.segmentActive",
        dca77f = "text.labelActive text.menuActive controls.tabActiveBorder controls.arrow controls.shareBorder controls.compactArrow bars.pointer bars.selected",
        ffd100 = "text.title text.heading text.wingHeading",
        f3e9d6 = "text.body",
        ffffff = "text.value",
        a8957a = "text.muted text.liveMuted text.bossTime controls.segmentText controls.deleteText controls.foldArrow",
        c2b098 = "text.label",
        e8c9a0 = "text.runLink controls.badgeArrow",
        ["0a0907"] = "bars.track controls.scrollTrack",
        ["0c0906"] = "controls.dropdownFill",
        a07a52 = "controls.scrollThumb",
    }
    ns.Theme:SetTheme("forever")
    for hex, paths in pairs(WANT) do
        for path in paths:gmatch("%S+") do eq(ns.Theme:Hex(path), hex, path) end
    end
    same({ ns.Theme:Color("bars.selected") }, { hexRGBA("dca77f", 0.16) }, "selected bar")
    same({ ns.Theme:Color("text.runName") }, { 0.91, 0.79, 0.63 }, "run name")
    same({ ns.Theme:Color("text.hero") }, { 1, 1, 1 }, "big number")
    same({ ns.Theme:Color("card.runBadge") }, { 0.86, 0.65, 0.5, 0.22 }, "run badge")
end)

test("Blizzard and Classic hold the chosen colors", function()
    local ns = boot()
    local WANT = {
        blizzard = {
            ["frame.board"] = "0a0a0a", ["frame.boardWood"] = "1c1c1c", ["frame.boardEdge"] = "9ad4ff",
            ["controls.dropdownBorder"] = "7fc4ff", ["text.title"] = "ffcc2e",
            ["text.body"] = "f0f0f0", ["controls.tabActiveBorder"] = "ffcc2e", ["controls.shareFill"] = "7a5c12",
            ["bars.pointer"] = "ffcc2e",
        },
        classic = {
            ["frame.board"] = "101010", ["frame.boardEdge"] = "686868", ["text.title"] = "ffd100",
            ["text.labelActive"] = "ffd100", ["card.rule"] = "696969", ["controls.shareFill"] = "7a1a12",
            ["controls.shareBorder"] = "b9a36a",
        },
    }
    for key, paths in pairs(WANT) do
        ns.Theme:SetTheme(key)
        for path, hex in pairs(paths) do eq(ns.Theme:Hex(path), hex, key .. " " .. path) end
    end
    ns.Theme:SetTheme("blizzard")
    eq(ns.Theme:Table("frame.liveBackdrop").edgeSize, 8, "a thinner live border")
    same({ ns.Theme:Color("bars.selected") }, { hexRGBA("ffcc2e", 0.16) }, "blizzard selected bar")
    same({ ns.Theme:Color("frame.liveBackground") }, { 0, 0, 0, 0.9 }, "blizzard live background")
    ns.Theme:SetTheme("classic")
    same({ ns.Theme:Color("frame.liveDivider") }, { 0.41, 0.41, 0.41, 0.6 }, "classic divider")
    same({ ns.Theme:Color("text.runName") }, { 1, 1, 0.63 }, "classic run name")
end)

test("Alliance and Horde hold the chosen colors", function()
    local ns = boot()
    local WANT = {
        alliance = {
            ["frame.board"] = "0d1626", ["frame.boardWood"] = "8695ab", ["frame.boardEdge"] = "c9d5e6",
            ["text.title"] = "ffd100", ["text.labelActive"] = "3fa7ff", ["controls.tabActiveBorder"] = "3fa7ff",
            ["controls.shareFill"] = "1d4f86", ["bars.pointer"] = "3fa7ff",
        },
        horde = {
            ["frame.board"] = "150a09", ["frame.boardWood"] = "6b1d12", ["frame.boardEdge"] = "a52a1c",
            ["text.title"] = "f0e0bd", ["text.labelActive"] = "ff5a1f", ["controls.tabActiveBorder"] = "ff5a1f",
            ["controls.shareFill"] = "7a1a12", ["bars.pointer"] = "ff5a1f",
        },
    }
    for key, paths in pairs(WANT) do
        ns.Theme:SetTheme(key)
        for path, hex in pairs(paths) do eq(ns.Theme:Hex(path), hex, key .. " " .. path) end
    end
    ns.Theme:SetTheme("alliance")
    same({ ns.Theme:Color("bars.selected") }, { hexRGBA("3fa7ff", 0.16) }, "alliance selected bar")
    same({ ns.Theme:Color("card.runBadge") }, { 0.25, 0.65, 1, 0.22 }, "alliance run badge")
    ns.Theme:SetTheme("horde")
    same({ ns.Theme:Color("bars.selected") }, { hexRGBA("ff5a1f", 0.16) }, "horde selected bar")
    same({ ns.Theme:Color("card.runBadge") }, { 1, 0.35, 0.12, 0.22 }, "horde run badge")
end)

test("each class theme's accent is the exact class color", function()
    local ns = boot()
    for _, class in ipairs(CLASSES) do
        local key, hex = class[1], class[3]
        ns.Theme:SetTheme(key)
        for _, path in ipairs({ "controls.tabActiveBorder", "controls.arrow", "controls.shareBorder",
            "controls.compactArrow", "bars.pointer", "bars.selected" }) do
            eq(ns.Theme:Hex(path), hex, key .. " " .. path)
        end
        same({ ns.Theme:Color("bars.selected") }, { hexRGBA(hex, key == "shaman" and 0.3 or 0.16) }, key .. " selected bar")
        -- Priest's white is softened on the rims only.
        local rim = key == "priest" and "bdbdbd" or hex
        eq(ns.Theme:Hex("frame.boardEdge"), rim, key .. " outer line")
        same({ ns.Theme:Color("frame.liveBorder") }, { hexRGBA(rim) }, key .. " live border")
        -- Shaman's deep blue is lightened where it is small text; Priest's white would not set
        -- the current tab or menu entry apart, so it is gold there.
        local text = ({ shaman = "529ee8", priest = "ffd766" })[key] or hex
        eq(ns.Theme:Hex("text.labelActive"), text, key .. " tab name")
        eq(ns.Theme:Hex("text.menuActive"), text, key .. " menu entry")
    end
end)

test("class themes draw the history details' title, headings and runs in white", function()
    local ns = boot()
    ns.Session:StartRun("The Deadmines", "dungeon"); ns.Session:StopRun()
    ns.History:Toggle()
    for _, class in ipairs(CLASSES) do
        local key = class[1]
        ns.Theme:SetTheme(key)
        eq(ns.Theme:Hex("text.detailTitle"), "ffffff", key .. " session title")
        eq(ns.Theme:Hex("text.heading"), "ffffff", key .. " column headings")
        eq(ns.Theme:Hex("text.runLink"), "ffffff", key .. " run names")
        same(ns.HistoryDetails.record.title._textColor, { 1, 1, 1, 1 }, key .. " drawn title")
    end
end)

test("the details title changes nothing in the other themes", function()
    local ns = boot()
    eq(ns.Themes.default.text.title, "ffc45c"); eq(ns.Themes.default.text.heading, "ffd100")
    eq(ns.Themes.default.text.detailTitle, "ffc45c")
    for _, key in ipairs({ "default", "forever", "blizzard", "classic", "alliance", "horde" }) do
        ns.Theme:SetTheme(key)
        eq(ns.Theme:Hex("text.detailTitle"), ns.Theme:Hex("text.title"), key)
    end
end)

test("class themes draw the live tooltip's title and card headings in white", function()
    local ns = boot()
    local T = ns.LiveTooltip
    ns.Session:StartRun("The Deadmines", "dungeon")
    T:Show(ns.LiveWindow.frame)
    for _, class in ipairs(CLASSES) do
        local key = class[1]
        ns.Theme:SetTheme(key)
        same(T.title._textColor, { 1, 1, 1, 1 }, key .. " title")
        for name, card in pairs(T.cards) do
            same(card.name._textColor, { 1, 1, 1, 1 }, key .. " " .. name .. " heading")
        end
    end
end)

test("the live tooltip's headings change nothing in the other themes", function()
    local ns = boot()
    eq(ns.Themes.default.text.liveTipTitle, "ffc45c"); eq(ns.Themes.default.text.liveTipHeading, "bcd0c4")
    for _, key in ipairs({ "default", "forever", "blizzard", "classic", "alliance", "horde" }) do
        ns.Theme:SetTheme(key)
        eq(ns.Theme:Hex("text.liveTipTitle"), ns.Theme:Hex("text.title"), key .. " title")
        eq(ns.Theme:Hex("text.liveTipHeading"), ns.Theme:Hex("text.label"), key .. " headings")
    end
end)

test("every theme sets the current menu entry apart from the others", function()
    local ns = boot()
    for _, entry in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(entry.key)
        ok(ns.Theme:Hex("text.menuActive") ~= ns.Theme:Hex("text.menuItem"), entry.key)
    end
end)

test("Priest and Shaman hold their own panel colors", function()
    local ns = boot()
    local WANT = {
        priest = { ["frame.board"] = "0e0f10", ["card.fill"] = "19191b" },
        shaman = { ["frame.board"] = "000912", ["card.fill"] = "00101f", ["controls.scrollThumb"] = "0054a6" },
    }
    for key, paths in pairs(WANT) do
        ns.Theme:SetTheme(key)
        for path, hex in pairs(paths) do eq(ns.Theme:Hex(path), hex, key .. " " .. path) end
    end
    ns.Theme:SetTheme("shaman")
    same({ ns.Theme:Color("frame.liveDivider") }, { hexRGBA("0070dd", 0.6) }, "shaman divider")
end)

test("the Mage theme is tinted toward the class color", function()
    local ns = boot()
    ns.Theme:SetTheme("mage")
    local WANT = { ["frame.board"] = "051013", ["card.fill"] = "091c21", ["card.border"] = "154450",
        ["card.runActive"] = "123842", ["controls.shareFill"] = "184c59", ["text.muted"] = "86a4ac" }
    for path, hex in pairs(WANT) do eq(ns.Theme:Hex(path), hex, path) end
end)

-- What a switch to each theme must put on the windows: the live window's colors, then the
-- history board, frame, outer line and tabs.
local RESTYLE = {
    forever = {
        liveBackground = { 0.067, 0.059, 0.047, 0.85 }, liveBorder = { 0.54, 0.38, 0.19, 1 },
        liveHeader = { 1, 0.82, 0 }, liveDivider = { 0.86, 0.65, 0.5, 0.22 },
        history = { "110f0c", "8a6231", "c9a063", "1a1510" },
    },
    blizzard = {
        liveBackground = { 0, 0, 0, 0.9 }, liveBorder = { 0.5, 0.77, 1, 0.65 },
        liveHeader = { 1, 0.8, 0.18 }, liveDivider = { 1, 0.8, 0.18, 0.22 },
        history = { "0a0a0a", "1c1c1c", { "9ad4ff", 0.6 }, "151515" },
    },
    classic = { -- the plate backdrop of its art is drawn in its own colors
        liveBackground = { 1, 1, 1, 1 }, liveBorder = { 1, 1, 1, 1 },
        liveHeader = { 1, 0.82, 0 }, liveDivider = { 0.41, 0.41, 0.41, 0.6 },
        history = { "101010", "3b3934", "686868", "1a1a1a" },
    },
    alliance = {
        liveBackground = { 0.051, 0.086, 0.149, 0.92 }, liveBorder = { 0.56, 0.63, 0.72, 1 },
        liveHeader = { 1, 0.82, 0 }, liveDivider = { 0.25, 0.65, 1, 0.3 },
        history = { "0d1626", "8695ab", "c9d5e6", "142139" },
    },
    horde = {
        liveBackground = { 0.082, 0.039, 0.035, 0.92 }, liveBorder = { 0.56, 0.15, 0.09, 1 },
        liveHeader = { 0.94, 0.88, 0.74 }, liveDivider = { 0.65, 0.16, 0.11, 0.55 },
        history = { "150a09", "6b1d12", "a52a1c", "210e0c" },
    },
}

for _, class in ipairs(CLASSES) do RESTYLE[class[1]] = { class = class } end

for key, want in pairs(RESTYLE) do
test(key .. " restyles the open windows, and Default brings back the exact old values", function()
    local regions = {}
    local ns = boot(function(mock)
        local index = mock.FrameMeta.__index
        local tracked = { SetColorTexture = true, SetTextColor = true, SetBackdropColor = true, SetBackdropBorderColor = true }
        mock.FrameMeta.__index = function(t, k)
            local v = index(t, k)
            if not tracked[k] then return v end
            return function(self, ...) regions[self] = true; return v(self, ...) end
        end
    end)
    local LW, H = ns.LiveWindow, ns.History
    ns.Session:StartRun("The Deadmines", "dungeon"); ns.Session:StopRun()
    H:Toggle()

    local function snapshot()
        local out = {}
        for r in pairs(regions) do
            local parts = {}
            for _, field in ipairs({ "_color", "_textColor", "_backdropColor", "_backdropBorder" }) do
                local c = rawget(r, field)
                parts[#parts + 1] = c and table.concat(c, ",") or "-"
            end
            out[r] = table.concat(parts, ";")
        end
        return out
    end
    local function has(r, g, b, a)
        for region in pairs(regions) do
            local c = rawget(region, "_color")
            if c and close(c[1], r) and close(c[2], g) and close(c[3], b) and close(c[4] or 1, a or 1) then return true end
        end
        return false
    end

    local before = snapshot()
    ns.Theme:SetTheme(key)
    if want.class then
        local hex = want.class[3]
        same(LW.frame._backdropBorder, { hexRGBA(key == "priest" and "bdbdbd" or hex) }, "live border")
        same(LW.lines.header._textColor, { hexRGBA(want.class[4]) }, "live header")
        ok(has(hexRGBA(ns.Theme:Hex("frame.board"))), "history board")
        ok(has(hexRGBA(hex)), "the class color on the history window")
    else
        same(LW.frame._backdropColor, want.liveBackground, "live background")
        same(LW.frame._backdropBorder, want.liveBorder, "live border")
        same(LW.lines.header._textColor, want.liveHeader, "live header")
        same(LW.divider._color, want.liveDivider, "divider")
        ok(has(hexRGBA(want.history[1])), "history board")
        local function color(v)
            if type(v) == "table" then return hexRGBA(v[1], v[2]) end
            return hexRGBA(v)
        end
        ok(has(color(want.history[2])), "history frame")
        ok(has(color(want.history[3])), "history outer line")
        ok(has(hexRGBA(want.history[4])), "history cards and tabs")
    end
    local GREENS = { "12201b", "1a2d26", "2c463b", "234034", "35604d", "2a4a3c", "3d5a4d", "5d7a6c",
        "0a1410", "9db3a7", "bcd0c4" }
    for region in pairs(regions) do
        for _, field in ipairs({ "_color", "_textColor", "_backdropColor", "_backdropBorder" }) do
            local c = rawget(region, field)
            for _, hex in ipairs(c and GREENS or {}) do
                local r, g, b = hexRGBA(hex)
                ok(not (close(c[1], r) and close(c[2], g) and close(c[3], b)), "default green left: " .. hex)
            end
        end
    end

    ns.Theme:SetTheme("default")
    local after = snapshot()
    local n = 0
    for r, was in pairs(before) do
        n = n + 1
        eq(after[r], was, "restored")
    end
    ok(n > 50, "compared " .. n .. " regions")
end)
end

local TITLES = { forever = "ffd100", blizzard = "ffcc2e", classic = "ffd100", alliance = "ffd100", horde = "f0e0bd" }
for _, class in ipairs(CLASSES) do TITLES[class[1]] = class[4] end

for key, title in pairs(TITLES) do
test("what " .. key .. " leaves out comes from the default", function()
    local ns = boot()
    ns.Theme:SetTheme(key)
    eq(ns.Themes[key].semantic, nil); eq(ns.Themes[key].chrome, nil); eq(ns.Themes[key].bars.parts, nil)
    eq(ns.Theme:Code("semantic.positive"), "|cff1eff00")
    same({ ns.Theme:Color("bars.xp") }, { 0.58, 0, 0.55 }, "xp bar")
    same({ ns.Theme:Color("bars.parts.gold.1") }, { 0.94, 0.75, 0.29 }, "chart part")
    eq(ns.Theme:Get("text.fonts.body"), "GameFontHighlight")
    eq(ns.Theme:String("chrome.icons.gold"), "INV_Misc_Coin_01")
    eq(ns.Theme:Code("text.title"), "|cff" .. title)
end)
end

test("Classic draws every window in the game's font files, and Default gives them back", function()
    local ns = boot(); local LW = ns.LiveWindow
    local function fontObject(file, size) return { GetFont = function() return file, size, "" end } end
    _G.GameFontHighlightSmall, _G.NumberFontNormalLarge = fontObject("small.ttf", 10), fontObject("number.ttf", 14)
    ns.Theme:SetTheme("classic")
    eq(LW.lines.header._fontFile, "Fonts\\FRIZQT__.TTF")
    eq(LW.lines.hero._fontFile, "Fonts\\ARIALN.TTF"); eq(LW.lines.hero._fontSize, 20); eq(LW.lines.hero._fontFlags, "OUTLINE")
    local fs = ns.Theme:FontString(LW.frame, "OVERLAY", "small")
    eq(fs._fontFile, "Fonts\\FRIZQT__.TTF", "text made later")
    ns.Theme:SetTheme("default")
    eq(LW.lines.header._fontFile, "small.ttf"); eq(fs._fontFile, "small.ttf"); eq(LW.lines.hero._fontFile, "number.ttf")
    eq(LW.lines.header._fontObject, _G.GameFontHighlightSmall)
    eq(LW.lines.hero._fontSize, 20); eq(LW.lines.hero._fontFlags, "OUTLINE")
    _G.GameFontHighlightSmall, _G.NumberFontNormalLarge = nil, nil
end)

test("the right-click menu opens under Classic without a disallowed call", function()
    local ns = boot()
    local menu = mock.installMenu()
    ns.Theme:SetTheme("classic")
    ns.LiveWindow:OpenMenu({})
    ok(#menu.entries > 6, "title, buttons and radios")
    menu.close()
    eq(table.concat(mock.disallowed, "\n"), "")

    -- The mock reports both ways, so a kept reference would be caught too.
    local setFont = menu.entries[1].frame.fontString.SetFont
    setFont()
    eq(table.concat(mock.disallowed, "\n"),
        "Use of function 'SetFont' is disallowed. (Index)\nUse of function 'SetFont' is disallowed (Call).")
    MenuUtil = nil
end)

test("Classic draws every menu entry in its font and puts the game's back", function()
    local ns = boot()
    local menu = mock.installMenu()
    ns.Theme:SetTheme("classic")
    ns.LiveWindow:OpenMenu({})
    for _, d in ipairs(menu.entries) do
        local fs = d.frame.fontString
        eq(fs:GetFont(), "Fonts\\FRIZQT__.TTF", d.text)
        eq(fs.fitted, "Fonts\\FRIZQT__.TTF", "width fitted to " .. d.text)
        eq(select(2, fs:GetFont()), 12, d.text)
        eq(fs:GetJustifyH(), "LEFT", d.text)
        eq(select(2, fs:GetTextColor()), d.enabled == false and 0.5 or d.title and 0.82 or 1, "color of " .. d.text)
    end
    eq(#mock.fonts, 1, "one font object, shared")
    eq(GameFontHighlight:GetFont(), "menu.ttf", "the game's font object is untouched")
    menu.close()
    for _, d in ipairs(menu.entries) do
        eq(d.frame.fontString:GetFontObject(), GameFontHighlight, d.text)
    end
    ns.LiveWindow:OpenMenu({})
    eq(#mock.fonts, 1, "reused the next time")

    -- The list menus (UI/History.lua) ask for it too.
    ns.Widgets.Menu({}, { { text = "a", func = function() end } })
    eq(menu.entries[1].frame.fontString:GetFont(), "Fonts\\FRIZQT__.TTF", "list menu")
    ns.Widgets.MenuFont(nil)
    menu.close()
    eq(table.concat(mock.disallowed, "\n"), "", "no banned method, in any of the menus")
    MenuUtil = nil
end)

test("Default makes no font calls on menu entries", function()
    local ns = boot()
    local menu = mock.installMenu()
    ns.LiveWindow:OpenMenu({})
    ok(#menu.entries > 6)
    menu.close()
    for _, d in ipairs(menu.entries) do
        eq(#d.initializers + #d.resetters, 0, d.text)
        eq(d.frame.fontString.fontCalls, 0, d.text)
    end
    eq(#mock.fonts, 0)
    MenuUtil = nil
end)

-- The art pass: the top band (Blizzard) and the collapse button (both).
local ART = { "frame.topBand", "controls.compactArt" }
local ART_OWNER = { ["frame.topBand"] = { blizzard = true }, ["controls.compactArt"] = { blizzard = true, classic = true } }

test("only Blizzard and Classic have art, and each only its own (the rest are off)", function()
    local ns = boot()
    for _, entry in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(entry.key)
        for _, path in ipairs(ART) do
            if ART_OWNER[path][entry.key] then
                eq(type(ns.Theme:Get(path)), "table", entry.key .. " " .. path)
            else
                eq(ns.Theme:Get(path), false, entry.key .. " " .. path)
            end
        end
    end
    ns.Theme:SetTheme("blizzard")
    local band = ns.Theme:Get("frame.topBand")
    eq(band.height, 20)
    same({ ns.Theme.RGBA(band.from) }, { 0.35, 0.35, 0.35, 0.45 }, "half the panel's alpha")
    same({ ns.Theme.RGBA(band.to) }, { hexRGBA("0a0a0a", 0) }, "into the board")
    ns.Theme:SetTheme("classic")
    eq(ns.Theme:Get("bars.art").pad, 3)
    eq(ns.Theme:String("bars.texture"), "Interface\\TargetingFrame\\UI-StatusBar")
    same({ ns.Theme:Color("bars.background") }, { 0, 0, 0, 0.25 }, "a quarter-black track")
    local bd = ns.Theme:Table("frame.liveBackdrop")
    eq(bd.bgFile, "Interface\\Tooltips\\UI-Tooltip-Background"); eq(bd.edgeSize, 1)
    local art = ns.Theme:Get("controls.compactArt")
    eq(art.collapse, "Interface\\Buttons\\UI-MinusButton-Up")
    eq(art.expand, "Interface\\Buttons\\UI-PlusButton-Up")
    eq(art.highlight, "Interface\\Buttons\\UI-PlusButton-Hilight")
    eq(art.size, 14); eq(art.always, true)
end)

-- Whether any texture of a slot of art is shown.
local function drawn(frame, slot)
    for _, t in ipairs((rawget(frame, "_art") or {})[slot] or {}) do
        if t:IsShown() then return true end
    end
    return false
end

-- What the live window shows of the art, for one theme.
local function liveArt(LW)
    return {
        band = LW.topBand:IsShown(),
        frame1 = drawn(LW.bar, "bar"), frame2 = drawn(LW.bar2, "bar"),
        button = LW.compactButton.art:IsShown(),
        arrow = LW.compactButton.up:IsShown() or LW.compactButton.down:IsShown(),
        bg = LW.frame._backdrop.bgFile,
    }
end

test("switching themes shows each theme's art and hides the rest", function()
    local ns = boot(); local LW = ns.LiveWindow
    local plain = liveArt(LW)
    eq(plain.band, false); eq(plain.frame1, false); eq(plain.frame2, false); eq(plain.button, false)
    eq(plain.arrow, true); eq(plain.bg, "Interface\\ChatFrame\\ChatFrameBackground")
    for _, key in ipairs({ "classic", "default", "classic", "blizzard", "forever", "classic", "mage" }) do
        ns.Theme:SetTheme(key)
        local a = liveArt(LW)
        eq(a.band, key == "blizzard", key .. " band")
        eq(a.frame1, key == "classic", key .. " bar frame"); eq(a.frame2, key == "classic", key .. " second bar frame")
        eq(a.button, key == "classic", key .. " plus/minus"); eq(a.arrow, key ~= "classic", key .. " arrow")
        eq(a.bg, key == "classic" and "Interface\\DialogFrame\\UI-DialogBox-Background"
            or "Interface\\ChatFrame\\ChatFrameBackground", key .. " panel")
    end
    ns.Theme:SetTheme("default")
    for k, v in pairs(liveArt(LW)) do eq(v, plain[k], "back to default: " .. k) end
end)

test("Blizzard's band is a vertical fade at the top of the live window", function()
    local ns = boot(); local LW = ns.LiveWindow
    ns.Theme:SetTheme("blizzard")
    local g = LW.topBand._gradient
    eq(g[1], "VERTICAL")
    same({ g[2].r, g[2].g, g[2].b, g[2].a }, { hexRGBA("0a0a0a", 0) }, "bottom: the board")
    same({ g[3].r, g[3].g, g[3].b, g[3].a }, { 0.35, 0.35, 0.35, 0.45 }, "top")
    eq(LW.topBand._height, 20)
    eq(LW.topBand._points[1][1], "TOPLEFT"); eq(LW.topBand._points[2][1], "TOPRIGHT")
end)

test("Classic frames the bars in the skill bar's border and swaps the arrow for plus/minus", function()
    local ns = boot(); local LW = ns.LiveWindow
    ns.Theme:SetTheme("classic")
    eq(rawget(LW.bar, "_art").bar[2]._texture, "Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    eq(LW.bar._barTexture, "Interface\\TargetingFrame\\UI-StatusBar")
    local b = LW.compactButton
    eq(b.art._texture, "Interface\\Buttons\\UI-MinusButton-Up", "open: minus collapses")
    eq(b.artHighlight._texture, "Interface\\Buttons\\UI-PlusButton-Hilight")
    LW:SetCompact(true)
    eq(b.art._texture, "Interface\\Buttons\\UI-PlusButton-Up", "compact: plus expands")
    eq(b.up:IsShown(), false); eq(b.down:IsShown(), false)
    ns.Theme:SetTheme("default")
    eq(b.art:IsShown(), false); eq(b.artHighlight:IsShown(), false)
    eq(b.down:IsShown(), true, "the arrow is back")
end)

test("Classic leaves room around framed bars; Default keeps its spacing", function()
    local ns = boot(); local LW = ns.LiveWindow
    local function y(bar) return bar._points[1][3] end
    local function check(pair) -- the pair is checked in tests/test_ui_pvp.lua
        LW:Refresh()
        eq(LW.bar:IsShown(), true); eq(LW.bar2:IsShown(), pair)
        local height, y1, y2 = LW.frame._height, y(LW.bar), pair and y(LW.bar2)
        ns.Theme:SetTheme("classic"); LW:Refresh()
        -- 6 more above the header, 3 below the divider, 7 at the bottom, and 3 above and below each bar.
        eq(LW.frame._height, height + 16 + (pair and 12 or 6), "room around each bar")
        eq(y(LW.bar), y1 - 9, "first bar")
        if pair then eq(y(LW.bar2), y2 - 15, "second bar") end
        ns.Theme:SetTheme("default"); LW:Refresh()
        eq(LW.frame._height, height); eq(y(LW.bar), y1)
        if pair then eq(y(LW.bar2), y2) end
    end
    check(false)
end)

-- Clients without the two-color SetGradient: the eight-number form, then a flat band.
test("Blizzard's band falls back on older clients", function()
    local ns = boot(); local LW = ns.LiveWindow
    local t = LW.topBand
    t.SetGradient = function() error("Usage: old client") end
    t.SetGradientAlpha = function(self, ...) self._gradientAlpha = { ... } end
    ns.Theme:SetTheme("blizzard")
    local g = t._gradientAlpha
    eq(g[1], "VERTICAL")
    same({ g[2], g[3], g[4], g[5] }, { hexRGBA("0a0a0a", 0) }, "bottom: the board")
    same({ g[6], g[7], g[8], g[9] }, { 0.35, 0.35, 0.35, 0.45 }, "top")
    eq(t:IsShown(), true)
    ns.Theme:SetTheme("default"); eq(t:IsShown(), false)

    t.SetGradient, t.SetGradientAlpha = false, false
    ns.Theme:SetTheme("blizzard")
    same(t._color, { 0.35, 0.35, 0.35, 0.225 }, "a faint flat band")
    eq(t:IsShown(), true)
end)
