-- Taco Sesh Tracker: themes. Each theme is a table of styles: colors, textures, fonts and alphas.
-- Layout (sizes, positions, padding, chart math) stays in the UI files. A theme may leave any
-- key out; ThemeManager.lua then takes it from "default".
--
-- Colors come in three forms: "rrggbb", { r, g, b } or { r, g, b, a } with 0-1 numbers, and
-- { "rrggbb", a }. Each value keeps the form the UI files used before themes, so the default
-- theme draws exactly what they drew. Fonts are font object names, under text.fonts; fontFile
-- and heroFile can name a font file to draw them in instead.
--
-- A theme's optional numeric "order" places it in the Theme menu: after "Default", lowest first,
-- ahead of the themes without one, which go by name. Themes with the same "group" string are
-- listed together in a fly-out of that name at the end of the menu.
local _, ns = ...

TacoSeshThemes = type(TacoSeshThemes) == "table" and TacoSeshThemes or {}
ns.Themes = TacoSeshThemes

TacoSeshThemes["default"] = {
    name = "Default",

    -- Window backgrounds.
    frame = {
        board = "12201b",           -- history window and tooltip: the board
        boardWood = "7a4a22",       -- the wood around it
        boardEdge = "d69a4c",       -- and the amber line outside
        liveBackdrop = {            -- the live window
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        },
        liveBackground = { 0, 0, 0, 0.7 },
        liveBorder = { 1, 0.7, 0.3, 0.8 },
        liveDivider = { 1, 0.82, 0, 0.22 }, -- above kills and loot
        topBand = false,            -- { height, inset, from, to }: a fade along the live window's top
        liveArt = false,            -- art for the live window's frame: { parts, width, side, top, gap, below,
                                    -- bottom, rise, title, backdrop, ... } (see TM:ArtSpec)
        historyArt = false,         -- the same for the history window: { parts, shift, rise, title, close, ... }
        dividerArt = false,         -- the live window's divider
        chartArt = false,           -- the history chart's panel
    },

    -- Boxes inside the windows: tooltip cards, run cards, list rows, the run badge.
    card = {
        fill = "1a2d26",            -- tooltip card
        border = "2c463b",
        iconEdge = "000000",        -- behind a card's icon
        runBadge = { 0.24, 0.6, 0.8, 0.22 }, -- live window, during a run
        run = "234034",             -- history: a run card
        runActive = "35604d",       -- the selected one
        artRun = false,             -- art for a run card, and for the selected one
        artRunActive = false,
        artRule = false,            -- and for the rule under a detail heading
        runHover = { "ffffff", 0.1 },
        rowActive = "2a4a3c",       -- history: the selected breakdown row
        rowHover = { "ffffff", 0.08 },
        rule = "3d5a4d",            -- the line under a section heading
        tagFill = "10151b",         -- boss list: the "Rare" tag
        tagEdge = "8fa3ba",
    },

    -- Fonts and text colors.
    text = {
        fonts = {
            body = "GameFontHighlight",
            small = "GameFontHighlightSmall",
            medium = "GameFontHighlightMedium",
            large = "GameFontHighlightLarge",
            title = "GameFontNormalLarge",
            live = "GameFontHighlightSmall",     -- live window
            liveMuted = "GameFontDisableSmall",  -- its units and small labels
            hero = "NumberFontNormalLarge",      -- its big number
        },
        fontFile = "",              -- "": the font objects' own faces
        heroFile = "",              -- the same for the big number
        heroFlags = "OUTLINE",
        title = "ffc45c",
        body = "f6f0df",
        value = "ffffff",
        muted = "9db3a7",
        label = "bcd0c4",
        labelActive = "ffc45c",     -- the selected tab's name
        heading = "ffd100",         -- section headings
        detailTitle = "ffc45c",     -- the history details: the record's name
        liveTipTitle = "ffc45c",    -- the live window's tooltip: "Taco Sesh"
        liveTipHeading = "bcd0c4",  -- and each card's name
        runLink = "99e6ff",         -- a run in the history's runs list
        menuItem = "ffffff",
        menuActive = "ffc45c",
        tipTitle = { 1, 1, 1 },     -- the game tooltip, first line
        tipLine = { 0.8, 0.8, 0.8 },
        tipText = { 1, 1, 1 },      -- minimap button tooltip: its numbers
        tipHint = { 0.7, 0.7, 0.7 }, -- and what the clicks do
        chatPrefix = "ffb347",      -- "Taco Sesh:" in chat
        liveHeader = { 1, 0.7, 0.3 },
        liveMuted = "8c8c8c",
        hero = { 1, 1, 1 },
        runName = { 0.6, 0.9, 1 },  -- the run badge
        wingHeading = "ffc45c",     -- boss list
        bossTime = "9c9c9c",
        tag = "d6e2f0",
    },

    -- Colors that carry a meaning.
    semantic = {
        positive = "1eff00",
        negative = "ff7f7f",
        partial = "ffd100",         -- bosses killed so far
        maxed = "7dffd0",           -- a standing with no next one
        cap = "ffc45c",             -- tooltip: honor cap reached
        capLive = "ffb84d",         -- live window: honor cap reached
        bossAlive = "f6f0df",
        bossDead = "8f988f",
        bossRare = "c9d6e6",
        bossDeadRare = "8794a3",
        bossDot = { 0.91, 0.29, 0.23 },
    },

    -- Progress bars and the history chart.
    bars = {
        texture = "Interface\\TargetingFrame\\UI-StatusBar",
        xp = { 0.58, 0, 0.55 },
        honor = { 0.64, 0.14, 0.12 },
        honorCapped = { 0.72, 0.42, 0 },
        standing = { 0, 0.6, 0.1 }, -- when the game has no color for a standing
        edge = { 1, 0.82, 0, 0.3 },
        background = { 0, 0, 0, 0.7 },
        art = false,                -- art around the live window's bars; `pad` is the room it takes above and below
        tipXp = { 0.65, 0.31, 0.82 },
        tipHonor = { 0.81, 0.27, 0.23 },
        track = "0a1410",
        -- Where each tab's amount came from, in the order the bars are stacked.
        parts = {
            xp = { "d680d1", "c058b8", "8a7aa8" },
            honor = { "dd5548" },
            gold = { "f0bf4a", "c46a1e", "a89a78" },
            rep = { { 0.25, 0.68, 0.35 } },
            loot = { { 0.37, 0.58, 0.78 } },
            jumps = { { 0.30, 0.72, 0.68 } },
            farm = { "5e94c7", "c46a1e", "a89a78" }, -- farm value: items, quests, coin
            auction = { "5e94c7", "c46a1e", "a89a78" },
        },
        loss = { 0.82, 0.22, 0.17 },
        selected = { "ffc45c", 0.16 },
        hover = { "ffffff", 0.07 },
        breakMark = "12201b",
        alpha = { normal = 0.72, selected = 1, short = 0.4, shortSelected = 0.75 },
        usualLine = { "f6f0df", 0.6 },
        baseline = "5d7a6c",
        dayTick = "3d5a4d",
        pointer = "ffc45c",         -- the arrow under the selected bar
    },

    -- Buttons, tabs, menus and scroll bars.
    controls = {
        arrow = "ffc45c",
        highlight = { "ffffff", 0.12 },
        dropdownFill = "0c0906",
        dropdownBorder = "8a6231",
        tabFill = "1a2d26",
        tabBorder = "2c463b",
        tabHighlight = { "ffffff", 0.08 },
        tabActiveFill = "2a4a3c",
        tabActiveBorder = "ffc45c",
        segmentFill = "12201b",
        segmentBorder = "3d5a4d",
        segmentActive = "35604d",
        segmentText = "9db3a7",
        segmentTextActive = "ffffff",
        shareFill = "b9651b",
        shareBorder = "ffc45c",
        actionFill = "5a3413",
        actionBorder = "b9813c",
        deleteText = "9db3a7",
        deleteHover = "ff9a8a",
        disabledAlpha = 0.45,
        dimAlpha = 0.35,
        scrollTrack = "0a1410",
        scrollThumb = "a5713a",
        badgeArrow = "99e6ff",
        compactArrow = "ffb84d",
        playIcon = "4be06a",        -- the live window's buttons for runs
        pauseIcon = "ffb84d",
        stopIcon = "ff5c4d",
        foldArrow = "9c9c9c",
        factionOn = "3fae5a",
        factionOff = "35604d",
        compactArt = false,         -- { collapse, expand, highlight }: the live window's collapse
                                    -- button in textures, in place of its arrows
        artTab = false,             -- art for a history tab, the selected one, and a dropdown
        artTabActive = false,
        artDropdown = false,
        artStepLeft = false,        -- the picker's older and newer buttons
        artStepRight = false,
        artSegment = false,         -- a chart segment, and the selected one
        artSegmentActive = false,
        artButton = false,          -- a button, and a dimmed one
        artButtonOff = false,
    },

    -- Icons and textures.
    chrome = {
        iconCrop = { 0.08, 0.92, 0.08, 0.92 },
        icons = {
            xp = "XP_Icon", gold = "INV_Misc_Coin_01", rep = "Achievement_Reputation_01",
            loot = "INV_Misc_Bag_08", jumps = "Spell_Magic_FeatherFall",
            clock = "INV_Misc_PocketWatch_01", kills = "INV_Sword_04",
            deaths = "INV_Misc_Bone_HumanSkull_01",
        },
        runIcons = { dungeon = "INV_Misc_Key_10", raid = "INV_Misc_Head_Dragon_01", manual = "INV_Misc_PocketWatch_01" },
        pinAtlas = "Waypoint-MapPin-Tracked",
        gripNormal = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up",
        gripPushed = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down",
        gripHighlight = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight",
        bossKilled = "Interface\\RaidFrame\\ReadyCheck-Ready",
        bossRareAtlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star",
        bossDotMask = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
        minimapHighlight = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight",
        minimapBackground = "Interface\\Minimap\\UI-Minimap-Background",
        minimapBorder = "Interface\\Minimap\\MiniMap-TrackingBorder",
    },
}

-- Warm near-black panels, a bronze frame, gold titles and a bronze accent. Colors that carry a
-- meaning, the XP/honor bars, chart parts, textures, icons and fonts come from "default".
TacoSeshThemes["forever"] = {
    name = "Forever",
    order = 10,

    frame = {
        board = "110f0c",
        boardWood = "8a6231",       -- the bronze rim
        boardEdge = "c9a063",
        liveBackground = { 0.067, 0.059, 0.047, 0.85 },
        liveBorder = { 0.54, 0.38, 0.19, 1 },
        liveDivider = { 0.86, 0.65, 0.5, 0.22 },
    },

    card = {
        fill = "1a1510",
        border = "6b4c26",
        runBadge = { 0.86, 0.65, 0.5, 0.22 },
        run = "1a1510",
        runActive = "3a2a18",
        rowActive = "3a2a18",
        rule = "6b4c26",
        tagFill = "110f0c",
    },

    text = {
        title = "ffd100",
        body = "f3e9d6",
        value = "ffffff",
        muted = "a8957a",
        label = "c2b098",
        labelActive = "dca77f",
        heading = "ffd100",
        detailTitle = "ffd100",
        liveTipTitle = "ffd100",
        liveTipHeading = "c2b098",
        wingHeading = "ffd100",
        liveHeader = { 1, 0.82, 0 },
        liveMuted = "a8957a",
        hero = { 1, 1, 1 },
        runLink = "e8c9a0",
        runName = { 0.91, 0.79, 0.63 },
        menuActive = "dca77f",
        bossTime = "a8957a",
    },

    bars = {
        track = "0a0907",
        selected = { "dca77f", 0.16 },
        breakMark = "110f0c",
        baseline = "6b4c26",
        dayTick = "6b4c26",
        pointer = "dca77f",
    },

    controls = {
        arrow = "dca77f",
        dropdownFill = "0c0906",
        dropdownBorder = "8a6231",
        tabFill = "1a1510",
        tabBorder = "6b4c26",
        tabActiveFill = "3a2a18",
        tabActiveBorder = "dca77f",
        segmentFill = "1a1510",
        segmentBorder = "6b4c26",
        segmentActive = "3a2a18",
        segmentText = "a8957a",
        shareFill = "8a6231",
        shareBorder = "dca77f",
        actionFill = "4a3119",
        actionBorder = "8a6231",
        deleteText = "a8957a",
        scrollTrack = "0a0907",
        scrollThumb = "a07a52",
        badgeArrow = "e8c9a0",
        compactArrow = "dca77f",
        foldArrow = "a8957a",
        factionOff = "6b4c26",
    },
}

-- Window art. A theme's art is a list of parts (see TM:ArtSpec) plus the numbers the windows lay
-- themselves out by. These build the lists the two themes with art share.
local FILES = "Interface\\"
local function ui(path) return FILES .. path end

-- Classic's title plate: a 3-slice of the dialog header, `w` by `h`, its top `y` above the frame.
local function plate(w, h, y)
    return { file = ui("DialogFrame\\UI-DialogBox-Header"), size = { 512, 128 }, crop = { 120, 392, 5, 77 },
        cut = 43, scale = h / 72, p1 = { "TOP", "TOP", 0, y }, w = w, h = h, layer = "ARTWORK", sub = 1 }
end

-- Classic's button face for a state ("Up" or "Disabled"), a 3-slice of the panel button.
local function face(state, out)
    return { file = ui("Buttons\\UI-Panel-Button-" .. state), size = { 128, 32 }, crop = { 0, 80, 0, 22 },
        cut = 12, scale = 1, out = out }
end

-- A small arrow icon of Classic's step buttons, at one side of the face.
local function step(file, point, x)
    return { file = ui("Buttons\\UI-SpellbookIcon-" .. file), size = { 32, 32 }, crop = { 4, 28, 4, 28 },
        p1 = { point, point, x, 0 }, w = 15, h = 15, layer = "ARTWORK" }
end

-- A source image's 3-slice that fills its box, as Classic's rule and divider do.
local function rule(out)
    return { file = ui("DialogFrame\\UI-DialogBox-Divider"), size = { 256, 32 }, crop = { 0, 193, 0, 16 },
        cut = 14, scale = 0.375, layer = "ARTWORK", out = out }
end

-- Classic's tooltip rim as a backdrop edge strip, `n` units thick.
local function rim(n, tint, sub)
    return { file = ui("Tooltips\\UI-Tooltip-Border"), size = { 128, 16 }, edge = n, tint = tint, sub = sub }
end

-- The 3-slice of a Blizzard atlas that fills its box.
local function slice(atlas, size, cut, scale, out, extra)
    local part = { atlas = atlas, size = size, cut = cut, scale = scale, out = out }
    for k, v in pairs(extra or {}) do part[k] = v end
    return part
end

-- Blizzard's red button in three pieces, covering the button and 2 above and below.
local function red(off)
    local state = off and "-disabled" or ""
    return {
        { atlas = "128-redbutton-left" .. state .. "-c60", size = { 114, 128 }, p1 = { "TOPLEFT", "TOPLEFT", 0, 2 },
            p2 = { "BOTTOMLEFT", "BOTTOMLEFT", 0, -2 }, w = 25.8 },
        { atlas = "_128-redbutton-center" .. state .. "-c60", size = { 64, 128 }, p1 = { "TOPLEFT", "TOPLEFT", 25.8, 2 },
            p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", -25.8, -2 } },
        { atlas = "128-redbutton-right" .. state .. "-c60", size = { 292, 128 }, crop = { 178, 292, 0, 128 },
            p1 = { "TOPRIGHT", "TOPRIGHT", 0, 2 }, p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, -2 }, w = 25.8 },
    }
end

-- Blizzard's metal window frame at scale `k`: corners fixed to the frame's own corners, edges between
-- them. Given the window's size, the long edges are cut in equal pieces so their grain isn't stretched.
local function metal(k, w, h)
    local z = k / 2
    local L, T, R, B = 25 * z, 26 * z, 5 * z, 13 * z
    local top, bot, cw = 100 * z, 40 * z, 60 * z
    local function name(part) return "ui-frame-metal-" .. part .. "-c60-2x" end
    local parts = {}
    local function add(part) part.layer = "BORDER"; parts[#parts + 1] = part end
    add({ atlas = name("cornertopleft"), size = { 190, 190 }, crop = { 0, 60, 0, 100 },
        p1 = { "TOPLEFT", "TOPLEFT", -L, T }, w = cw, h = top })
    add({ atlas = name("cornertopright"), size = { 190, 190 }, crop = { 130, 190, 0, 100 },
        p1 = { "TOPRIGHT", "TOPRIGHT", R, T }, w = cw, h = top })
    add({ atlas = name("cornerbottomleft"), size = { 190, 200 }, crop = { 0, 60, 160, 200 },
        p1 = { "BOTTOMLEFT", "BOTTOMLEFT", -L, -B }, w = cw, h = bot })
    add({ atlas = name("cornerbottomright"), size = { 190, 200 }, crop = { 130, 190, 160, 200 },
        p1 = { "BOTTOMRIGHT", "BOTTOMRIGHT", R, -B }, w = cw, h = bot })
    if w and h then
        local across, down = (w + L + R - 2 * cw) / 6, (h + T + B - top - bot) / 4
        for i = 0, 5 do
            add({ atlas = "_" .. name("edgetop"), size = { 256, 190 }, crop = { 0, 256, 0, 100 },
                p1 = { "TOPLEFT", "TOPLEFT", -L + cw + i * across, T }, w = across, h = top })
            add({ atlas = "_" .. name("edgebottom"), size = { 256, 200 }, crop = { 0, 256, 160, 200 },
                p1 = { "BOTTOMLEFT", "BOTTOMLEFT", -L + cw + i * across, -B }, w = across, h = bot })
        end
        for i = 0, 3 do
            add({ atlas = "!" .. name("edgeleft"), size = { 190, 256 }, crop = { 0, 60, 0, 256 },
                p1 = { "TOPLEFT", "TOPLEFT", -L, T - top - i * down }, w = cw, h = down })
            add({ atlas = "!" .. name("edgeright"), size = { 190, 256 }, crop = { 130, 190, 0, 256 },
                p1 = { "TOPRIGHT", "TOPRIGHT", R, T - top - i * down }, w = cw, h = down })
        end
    else
        add({ atlas = "_" .. name("edgetop"), size = { 256, 190 }, crop = { 0, 256, 0, 100 },
            p1 = { "TOPLEFT", "TOPLEFT", -L + cw, T }, p2 = { "TOPRIGHT", "TOPRIGHT", R - cw, T }, h = top })
        add({ atlas = "_" .. name("edgebottom"), size = { 256, 200 }, crop = { 0, 256, 160, 200 },
            p1 = { "BOTTOMLEFT", "BOTTOMLEFT", -L + cw, -B }, p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", R - cw, -B }, h = bot })
        add({ atlas = "!" .. name("edgeleft"), size = { 190, 256 }, crop = { 0, 60, 0, 256 },
            p1 = { "TOPLEFT", "TOPLEFT", -L, T - top }, p2 = { "BOTTOMLEFT", "BOTTOMLEFT", -L, -B + bot }, w = cw })
        add({ atlas = "!" .. name("edgeright"), size = { 190, 256 }, crop = { 130, 190, 0, 256 },
            p1 = { "TOPRIGHT", "TOPRIGHT", R, T - top }, p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", R, -B + bot }, w = cw })
    end
    return parts
end

-- A list of parts followed by more parts.
local function join(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, part in ipairs((select(i, ...))) do out[#out + 1] = part end
    end
    return out
end

local function plateBackdrop(tileSize, edgeSize, inset)
    return {
        bgFile = ui("DialogFrame\\UI-DialogBox-Background"), edgeFile = ui("DialogFrame\\UI-DialogBox-Border"),
        tile = true, tileSize = tileSize, edgeSize = edgeSize,
        insets = { left = inset, right = inset, top = inset, bottom = inset },
    }
end

-- Stock modern panels: near-black windows, grey frames, bright gold titles and accent.
TacoSeshThemes["blizzard"] = {
    name = "Blizzard",
    order = 20,

    frame = {
        board = "0a0a0a",
        boardWood = "1c1c1c",
        boardEdge = { "9ad4ff", 0.6 },  -- the thin light blue trim
        liveBackdrop = { edgeSize = 8 },
        liveBackground = { 0, 0, 0, 0.9 },
        liveBorder = { 0.5, 0.77, 1, 0.65 },
        liveDivider = { 1, 0.8, 0.18, 0.22 },
        -- Light grey at half the panel's alpha, fading into the board.
        topBand = { height = 20, inset = 3, from = { 0.35, 0.35, 0.35, 0.45 }, to = { "0a0a0a", 0 } },
        -- The game's metal frame over a bronze board. With no atlases (no art) the window stays as above.
        liveArt = {
            width = 228, side = 12, top = 7, gap = 9, below = 4, bottom = 5, rise = 0,
            title = { size = 12 },
            parts = join({
                { atlas = "bank-frame-background-c60", size = { 256, 256 }, crop = { 0, 256, 0, 140 },
                    p1 = { "TOPLEFT", "TOPLEFT", 3, -19 }, p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", -3, 3 }, sub = 0 },
                { color = { 0.02, 0.01, 0, 0.45 }, p1 = { "TOPLEFT", "TOPLEFT", 3, -19 },
                    p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", -3, 3 }, sub = 1 },
                { color = "1a0f08", p1 = { "TOPLEFT", "TOPLEFT", 3, -3 }, p2 = { "BOTTOMRIGHT", "TOPRIGHT", -3, -24 }, sub = 2 },
            }, metal(0.95)),
        },
        historyArt = {
            shift = 12, rise = 0,
            title = { point = "CENTER", relPoint = "TOP", x = 0, y = -14.5, size = 13 },
            close = { x = -8, y = -3.5, size = 22 },
            parts = join({
                { atlas = "heavybronze-frame-background-c60", size = { 1024, 1024 }, crop = { 0, 1024, 0, 640 },
                    p1 = { "TOPLEFT", "TOPLEFT", 4, -24 }, p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 4 }, sub = 0 },
                { color = { 0, 0, 0, 0.2 }, p1 = { "TOPLEFT", "TOPLEFT", 4, -24 },
                    p2 = { "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 4 }, sub = 1 },
                { color = "1a0f08", p1 = { "TOPLEFT", "TOPLEFT", 4, -4 }, p2 = { "BOTTOMRIGHT", "TOPRIGHT", -4, -26 }, sub = 2 },
            }, metal(1, 820, 532)),
        },
        chartArt = { barTexture = ui("TargetingFrame\\UI-StatusBar"), barAlpha = 0.92, parts = {
            { color = { 0, 0, 0, 0.45 }, out = { -2, -2, -2, -2 }, sub = 1 },
            { atlas = "common-insideframe-c60-2x", size = { 214, 214 }, margin = 50, scale = 0.5, out = { 2, 2, 1, 3 }, sub = 2 },
        } },
        dividerArt = { parts = {
            slice("bank-divider-c60-2x", { 864, 32 }, 40, 0.28, { 6, 6, 4, 4 }, { layer = "ARTWORK" }),
        } },
    },

    card = {
        fill = "141414",
        border = "2e2e2e",
        runBadge = { 1, 0.8, 0.18, 0.18 },
        run = "161616",
        runActive = "2a2418",
        rowActive = "2a2418",
        rule = "2e2e2e",
        tagFill = "0a0a0a",
        artRun = { parts = {
            slice("common-button-list-small-c60-2x", { 338, 66 }, 30, 0.5, { 3, 3, 3, 3 }),
            rim(6, { 0.45, 0.3, 0.15, 0.9 }, 3),
        } },
        artRunActive = { parts = {
            slice("common-button-list-small-c60-2x", { 338, 66 }, 30, 0.5, { 3, 3, 3, 3 }),
            slice("common-button-list-small-selected-c60-2x", { 338, 66 }, 30, 0.5, { 3, 3, 3, 3 }, { sub = 3 }),
            rim(6, { 0.45, 0.3, 0.15, 0.9 }, 4),
        } },
        artRule = { parts = {
            slice("bank-divider-c60-2x", { 864, 32 }, 40, 0.25, { 4, 4, 3.5, 3.5 }, { layer = "ARTWORK" }),
        } },
    },

    text = {
        title = "ffcc2e",
        body = "f0f0f0",
        value = "ffffff",
        muted = "a9a9a9",
        label = "c8c8c8",
        labelActive = "ffcc2e",
        heading = "ffcc2e",
        detailTitle = "ffcc2e",
        liveTipTitle = "ffcc2e",
        liveTipHeading = "c8c8c8",
        wingHeading = "ffcc2e",
        liveHeader = { 1, 0.8, 0.18 },
        liveMuted = "a9a9a9",
        hero = { 1, 1, 1 },
        runLink = "ffe08a",
        runName = { 1, 0.88, 0.54 },
        menuActive = "ffcc2e",
        bossTime = "a9a9a9",
    },

    bars = {
        art = { pad = 4, parts = {
            slice("common-stat-bar-heavy-bg-c60-2x", { 262, 52 }, 40, 0.5, { 8, 8, 7.5, 7.5 }, { sub = 1 }),
        } },
        track = "262626",
        selected = { "ffcc2e", 0.16 },
        breakMark = "0a0a0a",
        baseline = "3a3a3a",
        dayTick = "2e2e2e",
        pointer = "ffcc2e",
    },

    controls = {
        arrow = "ffcc2e",
        dropdownFill = "0d0d0d",
        dropdownBorder = { "7fc4ff", 0.6 },
        tabFill = "151515",
        tabBorder = "2a2a2a",
        tabActiveFill = "2a2418",
        tabActiveBorder = "ffcc2e",
        segmentFill = "151515",
        segmentBorder = "2e2e2e",
        segmentActive = "2a2418",
        segmentText = "a9a9a9",
        shareFill = "7a5c12",
        shareBorder = "ffcc2e",
        actionFill = "5a430d",
        actionBorder = "b8932a",
        deleteText = "a9a9a9",
        scrollTrack = "111111",
        scrollThumb = "555555",
        badgeArrow = "ffe08a",
        compactArrow = "ffcc2e",
        foldArrow = "a9a9a9",
        factionOff = "2e2e2e",
        compactArt = { atlas = true, collapse = "128-redbutton-minus-c60", expand = "128-redbutton-plus-c60",
            size = 16, always = true },
        artTab = { shift = { 2, -1 }, parts = {
            slice("common-internaltab-c60-2x", { 192, 60 }, 30, 0.5, { 3, 3, 7, 2 }),
        } },
        artTabActive = { parts = {
            slice("common-internaltab-selected-c60-2x", { 192, 60 }, 30, 0.5, { 3, 3, 7, 2 }),
        } },
        artDropdown = { parts = {
            slice("common-dropdown-textholder-c60-2x", { 108, 82 }, 50, 0.5, { 5, 5, 9, 10 }),
            { atlas = "common-dropdown-a-button-c60-2x", size = { 54, 54 }, p1 = { "TOPRIGHT", "TOPRIGHT", 3, 0.5 },
                w = 27, h = 27, layer = "ARTWORK" },
        } },
        artStepLeft = { label = "ffffff", parts = {
            slice("common-dropdown-b-button-c60-2x", { 194, 52 }, { 60, 24 }, 0.5, { 4, 4, 2, 2 }, { flipH = true }),
        } },
        artStepRight = { label = "ffffff", parts = {
            slice("common-dropdown-b-button-c60-2x", { 194, 52 }, { 24, 60 }, 0.5, { 4, 4, 2, 2 }),
        } },
        artSegment = { label = "a9a9a9", parts = {
            slice("common-button-tertiary-normal-small-c60-2x", { 130, 50 }, 34, 0.5, { 3, 3, 2.5, 2.5 }),
        } },
        artSegmentActive = { label = "ffffff", parts = {
            slice("common-button-tertiary-selected-small-c60-2x", { 130, 50 }, 34, 0.5, { 3, 3, 2.5, 2.5 }),
        } },
        artButton = { label = "ffd100", parts = red(false) },
        artButtonOff = { label = "8a8a8a", parts = red(true) },
    },
}

-- Vanilla look: dark tooltip-black windows, thin grey rims, classic gold labels, a red share
-- button and the game's own font files, so a swapped font doesn't reach these windows.
TacoSeshThemes["classic"] = {
    name = "Classic",
    order = 30,

    frame = {
        board = "101010",
        boardWood = "3b3934",
        boardEdge = "686868",
        liveBackdrop = {            -- the tooltip's background inside a 1-unit rim
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        },
        liveBackground = { 0.063, 0.063, 0.063, 0.92 },
        liveBorder = { 0.41, 0.41, 0.41, 1 },
        liveDivider = { 0.41, 0.41, 0.41, 0.6 },
        -- The dialog box's own frame and title plate. Its parts reach past the window's edges by `rise`.
        liveArt = {
            width = 232, side = 14, top = 14, gap = 0, below = 3, bottom = 7, rise = 11,
            title = { point = "CENTER", relPoint = "TOP", x = 0, y = -2, size = 10 },
            backdrop = plateBackdrop(32, 22, 5), backdropColor = { 1, 1, 1, 1 }, backdropBorder = { 1, 1, 1, 1 },
            parts = { { color = { 0.03, 0.03, 0.05, 0.55 }, out = { -5, -5, -5, -5 }, sub = 1 }, plate(108, 26, 11) },
        },
        historyArt = {
            shift = 0, rise = 25,
            title = { point = "CENTER", relPoint = "TOP", x = 0, y = 8, size = 14 },
            close = { x = -12, y = -12, size = 20 },
            backdrop = plateBackdrop(32, 32, 8), backdropColor = { 1, 1, 1, 1 }, backdropBorder = { 1, 1, 1, 1 },
            parts = { { color = { 0.03, 0.03, 0.05, 0.7 }, out = { -8, -8, -8, -8 }, sub = 1 }, plate(220, 34, 25) },
        },
        chartArt = { barTexture = ui("TargetingFrame\\UI-StatusBar"), barAlpha = 0.92, parts = {
            { color = { 0, 0, 0, 0.45 }, out = { -3, -3, -3, -3 }, sub = 1 },
            rim(16, { 0.8, 0.8, 0.8 }, 2),
        } },
        dividerArt = { parts = { rule({ 4, 4, 1.5, 3.5 }) } },
    },

    card = {
        fill = "1a1a1a",
        border = "4a4a4a",
        runBadge = { 1, 0.82, 0, 0.18 },
        run = "1a1a1a",
        runActive = "3a3a3a",
        rowActive = "3a3a3a",
        rule = "696969",
        tagFill = "101010",
        artRun = { parts = {
            { color = { 0.1, 0.1, 0.12, 0.9 }, out = { -2, -2, -2, -2 }, sub = 1 },
            rim(9, { 0.55, 0.55, 0.55 }, 2),
        } },
        artRunActive = { parts = {
            { color = { 0.1, 0.1, 0.12, 0.9 }, out = { -2, -2, -2, -2 }, sub = 1 },
            { file = ui("QuestFrame\\UI-QuestTitleHighlight"), size = { 128, 16 }, out = { -2, -2, -2, -2 },
                tint = { 1, 1, 1, 0.75 }, add = true, sub = 2 },
            rim(9, { 1, 0.82, 0 }, 3),
        } },
        artRule = { parts = { rule({ 2, 2, 2.5, 2.5 }) } },
    },

    text = {
        fontFile = "Fonts\\FRIZQT__.TTF",
        heroFile = "Fonts\\ARIALN.TTF",
        title = "ffd100",
        body = "ffffff",
        value = "ffffff",
        muted = "9a9a9a",
        label = "c8c8c8",
        labelActive = "ffd100",
        heading = "ffd100",
        detailTitle = "ffd100",
        liveTipTitle = "ffd100",
        liveTipHeading = "c8c8c8",
        wingHeading = "ffd100",
        liveHeader = { 1, 0.82, 0 },
        liveMuted = "9a9a9a",
        hero = { 1, 1, 1 },
        runLink = "ffffa0",
        runName = { 1, 1, 0.63 },
        menuActive = "ffd100",
        bossTime = "9a9a9a",
    },

    bars = {
        -- The skill bar's border around each bar, reaching 5 units past it.
        art = { pad = 3, parts = {
            { color = { 0, 0, 0, 0.6 }, sub = 1 },
            { file = ui("PaperDollInfoFrame\\UI-Character-Skills-BarBorder"), size = { 256, 32 }, crop = { 0, 256, 3, 29 },
                cut = 20, scale = 0.8, out = { 5, 5, 5, 5 }, layer = "OVERLAY", sub = -1 },
        } },
        background = { 0, 0, 0, 0.25 },
        edge = { 0, 0, 0, 0.8 },
        track = "0a0a0a",
        selected = { "ffd100", 0.16 },
        breakMark = "101010",
        baseline = "686868",
        dayTick = "3a3a3a",
        pointer = "ffd100",
    },

    controls = {
        arrow = "ffd100",
        dropdownFill = "0a0a0a",
        dropdownBorder = "686868",
        tabFill = "1a1a1a",
        tabBorder = "686868",
        tabActiveFill = "3a3a3a",
        tabActiveBorder = "ffd100",
        segmentFill = "1a1a1a",
        segmentBorder = "4a4a4a",
        segmentActive = "3a3a3a",
        segmentText = "9a9a9a",
        shareFill = "7a1a12",
        shareBorder = "b9a36a",
        actionFill = "7a1a12",
        actionBorder = "b9a36a",
        deleteText = "9a9a9a",
        scrollTrack = "0a0a0a",
        scrollThumb = "8f8a80",
        badgeArrow = "ffffa0",
        compactArrow = "ffd100",
        foldArrow = "9a9a9a",
        factionOff = "4a4a4a",
        compactArt = {              -- the quest log's minus and plus
            collapse = "Interface\\Buttons\\UI-MinusButton-Up",
            expand = "Interface\\Buttons\\UI-PlusButton-Up",
            highlight = "Interface\\Buttons\\UI-PlusButton-Hilight",
            size = 14, always = true,
        },
        artTab = { shift = { 2, -1 }, parts = { {
            file = ui("PaperDollInfoFrame\\UI-Character-InActiveTab"), size = { 128, 32 }, crop = { 6, 122, 0, 32 },
            flipV = true, cut = 20, scale = 1, out = { 3, 3, 5, 1 } } } },
        artTabActive = { parts = { {
            file = ui("PaperDollInfoFrame\\UI-Character-ActiveTab"), size = { 128, 64 }, crop = { 4, 120, 0, 36 },
            flipV = true, cut = 20, scale = 1, out = { 3, 3, 9, 2 } } } },
        artDropdown = { parts = {
            { color = { 0, 0, 0, 0.8 }, out = { -3, -3, -3, -3 }, sub = 1 },
            rim(10),
            -- The arrow's file points right: turned a quarter to point down.
            { file = ui("Buttons\\UI-SpellbookIcon-NextPage-Up"), size = { 32, 32 }, crop = { 3, 29, 3, 29 }, turn = true,
                p1 = { "RIGHT", "RIGHT", -2, 0 }, w = 18, h = 18, layer = "ARTWORK" },
        } },
        artStepLeft = { label = "ffd100", parts = { face("Up"), step("PrevPage-Up", "LEFT", 3) } },
        artStepRight = { label = "ffd100", parts = { face("Up"), step("NextPage-Up", "RIGHT", -3) } },
        artSegment = { label = "9a9a9a", parts = { face("Disabled", { 0, 0, 1, 1 }) } },
        artSegmentActive = { label = "ffd100", parts = { face("Up", { 0, 0, 1, 1 }) } },
        artButton = { label = "ffd100", parts = { face("Up") } },
        artButtonOff = { label = "8a8a8a", parts = { face("Disabled") } },
    },
}

-- Deep navy panels inside a silver rim, gold titles and a bright blue accent.
TacoSeshThemes["alliance"] = {
    name = "Alliance",
    order = 40,

    frame = {
        board = "0d1626",
        boardWood = "8695ab",       -- the silver rim
        boardEdge = "c9d5e6",
        liveBackground = { 0.051, 0.086, 0.149, 0.92 },
        liveBorder = { 0.56, 0.63, 0.72, 1 },
        liveDivider = { 0.25, 0.65, 1, 0.3 },
    },

    card = {
        fill = "142139",
        border = "2b405f",
        runBadge = { 0.25, 0.65, 1, 0.22 },
        run = "142139",
        runActive = "1b3459",
        rowActive = "1b3459",
        rule = "2b405f",
        tagFill = "0d1626",
    },

    text = {
        title = "ffd100",
        body = "e6eefb",
        value = "ffffff",
        muted = "8ea3c2",
        label = "b4c4de",
        labelActive = "3fa7ff",
        heading = "ffd100",
        detailTitle = "ffd100",
        liveTipTitle = "ffd100",
        liveTipHeading = "b4c4de",
        wingHeading = "ffd100",
        liveHeader = { 1, 0.82, 0 },
        liveMuted = "8ea3c2",
        hero = { 1, 1, 1 },
        runLink = "9fd0ff",
        runName = { 0.62, 0.82, 1 },
        menuActive = "3fa7ff",
        bossTime = "8ea3c2",
    },

    bars = {
        track = "070d18",
        selected = { "3fa7ff", 0.16 },
        breakMark = "0d1626",
        baseline = "2b405f",
        dayTick = "2b405f",
        pointer = "3fa7ff",
    },

    controls = {
        arrow = "3fa7ff",
        dropdownFill = "0a111f",
        dropdownBorder = "8695ab",
        tabFill = "142139",
        tabBorder = "2b405f",
        tabActiveFill = "1b3459",
        tabActiveBorder = "3fa7ff",
        segmentFill = "142139",
        segmentBorder = "2b405f",
        segmentActive = "1b3459",
        segmentText = "8ea3c2",
        shareFill = "1d4f86",
        shareBorder = "3fa7ff",
        actionFill = "1d4f86",
        actionBorder = "3480c4",
        deleteText = "8ea3c2",
        scrollTrack = "070d18",
        scrollThumb = "8695ab",
        badgeArrow = "9fd0ff",
        compactArrow = "3fa7ff",
        foldArrow = "8ea3c2",
        factionOff = "2b405f",
    },
}

-- Red-tinted near-black panels inside a crimson rim, bone-white titles and an ember accent.
TacoSeshThemes["horde"] = {
    name = "Horde",
    order = 50,

    frame = {
        board = "150a09",
        boardWood = "6b1d12",       -- the crimson rim
        boardEdge = "a52a1c",
        liveBackground = { 0.082, 0.039, 0.035, 0.92 },
        liveBorder = { 0.56, 0.15, 0.09, 1 },
        liveDivider = { 0.65, 0.16, 0.11, 0.55 },
    },

    card = {
        fill = "210e0c",
        border = "6b1d12",
        runBadge = { 1, 0.35, 0.12, 0.22 },
        run = "210e0c",
        runActive = "4a120d",
        rowActive = "4a120d",
        rule = "6b1d12",
        tagFill = "150a09",
    },

    text = {
        title = "f0e0bd",
        body = "f3e6dd",
        value = "ffffff",
        muted = "a89084",
        label = "c9b2a6",
        labelActive = "ff5a1f",
        heading = "f0e0bd",
        detailTitle = "f0e0bd",
        liveTipTitle = "f0e0bd",
        liveTipHeading = "c9b2a6",
        wingHeading = "f0e0bd",
        liveHeader = { 0.94, 0.88, 0.74 },
        liveMuted = "a89084",
        hero = { 1, 1, 1 },
        runLink = "ffb08a",
        runName = { 1, 0.69, 0.54 },
        menuActive = "ff5a1f",
        bossTime = "a89084",
    },

    bars = {
        track = "0e0706",
        selected = { "ff5a1f", 0.16 },
        breakMark = "150a09",
        baseline = "6b1d12",
        dayTick = "6b1d12",
        pointer = "ff5a1f",
    },

    controls = {
        arrow = "ff5a1f",
        dropdownFill = "100706",
        dropdownBorder = "8f2718",
        tabFill = "210e0c",
        tabBorder = "6b1d12",
        tabActiveFill = "4a120d",
        tabActiveBorder = "ff5a1f",
        segmentFill = "210e0c",
        segmentBorder = "6b1d12",
        segmentActive = "4a120d",
        segmentText = "a89084",
        shareFill = "7a1a12",
        shareBorder = "ff5a1f",
        actionFill = "7a1a12",
        actionBorder = "c4471a",
        deleteText = "a89084",
        scrollTrack = "0e0706",
        scrollThumb = "8f4a3c",
        badgeArrow = "ffb08a",
        compactArrow = "ff5a1f",
        foldArrow = "a89084",
        factionOff = "6b1d12",
    },
}

-- Class themes: one per class, in the game's own class color (RAID_CLASS_COLORS), with panels
-- tinted toward it. The class color is the rim and the accent; the other shades are mixed from it.

-- "rrggbb": `share` of color a over color b.
local function mix(a, b, share)
    local out = {}
    for i = 1, 5, 2 do
        local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
        out[#out + 1] = string.format("%02x", math.floor(x * share + y * (1 - share) + 0.5))
    end
    return table.concat(out)
end

-- { r, g, b } or, with `alpha`, { r, g, b, a } in 0-1.
local function numbers(hex, alpha)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255, alpha }
end

-- `own` overrides what a hard color needs: tint (the panels), rim, text (the accent as small
-- text), title (how much of the class color the titles keep), selected and divider (alphas, for a
-- color too dark to show at the usual ones).
local function classTheme(key, name, color, own)
    own = own or {}
    local tint, rim, accentText = own.tint or color, own.rim or color, own.text or color
    local board, card = mix(tint, "000000", 0.08), mix(tint, "000000", 0.14)
    local border, active = mix(tint, "000000", 0.34), mix(tint, "000000", 0.28)
    local track = mix(tint, "000000", 0.04)
    local muted, label = mix(tint, "9a9a9a", 0.22), mix(tint, "c4c4c4", 0.22)
    local title, link = mix(color, "ffffff", own.title or 0.55), mix(color, "ffffff", 0.6)

    TacoSeshThemes[key] = {
        name = name,
        group = "Classes",

        frame = {
            board = board,
            boardWood = mix(rim, "000000", 0.45),
            boardEdge = rim,
            liveBackground = numbers(board, 0.92),
            liveBorder = numbers(rim, 1),
            liveDivider = numbers(color, own.divider or 0.35),
        },

        card = {
            fill = card,
            border = border,
            runBadge = numbers(color, 0.22),
            run = card,
            runActive = active,
            rowActive = active,
            rule = border,
            tagFill = board,
        },

        text = {
            title = title,
            body = "f2f0ee",
            value = "ffffff",
            muted = muted,
            label = label,
            labelActive = accentText,
            heading = "ffffff",     -- white in the history details: the tints were hard to read
            detailTitle = "ffffff",
            liveTipTitle = "ffffff",
            liveTipHeading = "ffffff",
            wingHeading = title,
            liveHeader = numbers(title),
            liveMuted = muted,
            hero = { 1, 1, 1 },
            runLink = "ffffff",
            runName = numbers(link),
            menuActive = accentText,
            bossTime = muted,
        },

        bars = {
            track = track,
            selected = { color, own.selected or 0.16 },
            breakMark = board,
            baseline = border,
            dayTick = border,
            pointer = color,
        },

        controls = {
            arrow = color,
            dropdownFill = mix(tint, "000000", 0.05),
            dropdownBorder = mix(rim, "000000", 0.6),
            tabFill = card,
            tabBorder = border,
            tabActiveFill = active,
            tabActiveBorder = color,
            segmentFill = card,
            segmentBorder = border,
            segmentActive = active,
            segmentText = muted,
            shareFill = mix(color, "000000", 0.38),
            shareBorder = color,
            actionFill = mix(color, "000000", 0.38),
            actionBorder = mix(color, "000000", 0.75),
            deleteText = muted,
            scrollTrack = track,
            scrollThumb = mix(color, "000000", 0.75),
            badgeArrow = link,
            compactArrow = color,
            foldArrow = muted,
            factionOff = border,
        },
    }
end

classTheme("druid", "Druid", "ff7c0a")
classTheme("hunter", "Hunter", "aad372")
classTheme("mage", "Mage", "3fc7eb")
classTheme("paladin", "Paladin", "f48cba")
-- White: cool grey panels, a softer rim, and gold for the current tab and menu entry, which white
-- text would not set apart.
classTheme("priest", "Priest", "ffffff", { tint = "b0b6c2", rim = "bdbdbd", text = "ffd766" })
classTheme("rogue", "Rogue", "fff468")
-- Deep blue: lightened where it is small text on a dark background, and stronger where it is a
-- faint fill.
classTheme("shaman", "Shaman", "0070dd", { text = mix("0070dd", "ffffff", 0.68), title = 0.45,
    selected = 0.3, divider = 0.6 })
classTheme("warlock", "Warlock", "8788ee")
classTheme("warrior", "Warrior", "c69b6d")
