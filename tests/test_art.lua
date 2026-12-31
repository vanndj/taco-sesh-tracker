-- Window art: the engine (TM:ArtSpec, Skin, Backdrop), the Classic and Blizzard art, and how the
-- live and history windows lay out with and without it.

local function near(a, b, msg)
    if type(a) ~= "number" or type(b) ~= "number" or math.abs(a - b) > 1e-6 then
        error((msg or "numbers differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2)
    end
end

local function nearList(t, want, msg)
    ok(type(t) == "table", (msg or "list") .. " is missing")
    eq(#t, #want, (msg or "list") .. " length")
    for i = 1, #want do near(t[i], want[i], (msg or "list") .. " [" .. i .. "]") end
end

-- A point of a region: { point, relativeTo, relPoint, x, y }.
local function pointIs(t, i, point, rel, relPoint, x, y, msg)
    local p = t._points[i]
    ok(p, (msg or "region") .. " has no point " .. i)
    eq(p[1], point, (msg or "region") .. " point " .. i)
    ok(p[2] == rel, (msg or "region") .. " point " .. i .. " is relative to something else")
    eq(p[3], relPoint, (msg or "region") .. " point " .. i .. " relative point")
    near(p[4], x, (msg or "region") .. " point " .. i .. " x")
    near(p[5], y, (msg or "region") .. " point " .. i .. " y")
end

-- A point set the short way, SetPoint(point, x, y).
local function P(t, i, point, x, y, msg)
    local p = t._points[i]
    ok(p, (msg or "region") .. " has no point " .. i)
    eq(p[1], point, (msg or "region") .. " point " .. i)
    near(p[2], x, (msg or "region") .. " point " .. i .. " x")
    near(p[3], y, (msg or "region") .. " point " .. i .. " y")
end

---------------------------------------------------------------------------
-- What each theme uses, written out
---------------------------------------------------------------------------
local ART_PATHS = {
    "frame.liveArt", "frame.historyArt", "frame.dividerArt", "frame.chartArt",
    "card.artRun", "card.artRunActive", "card.artRule",
    "bars.art",
    "controls.artTab", "controls.artTabActive", "controls.artDropdown", "controls.artStepLeft",
    "controls.artStepRight", "controls.artSegment", "controls.artSegmentActive", "controls.artButton",
    "controls.artButtonOff",
}

local CLASSIC_FILES = {
    "Interface\\Buttons\\UI-MinusButton-Up",
    "Interface\\Buttons\\UI-Panel-Button-Disabled",
    "Interface\\Buttons\\UI-Panel-Button-Up",
    "Interface\\Buttons\\UI-PlusButton-Hilight",
    "Interface\\Buttons\\UI-PlusButton-Up",
    "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up",
    "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
    "Interface\\DialogFrame\\UI-DialogBox-Background",
    "Interface\\DialogFrame\\UI-DialogBox-Border",
    "Interface\\DialogFrame\\UI-DialogBox-Divider",
    "Interface\\DialogFrame\\UI-DialogBox-Header",
    "Interface\\PaperDollInfoFrame\\UI-Character-ActiveTab",
    "Interface\\PaperDollInfoFrame\\UI-Character-InActiveTab",
    "Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder",
    "Interface\\QuestFrame\\UI-QuestTitleHighlight",
    "Interface\\TargetingFrame\\UI-StatusBar",
    "Interface\\Tooltips\\UI-Tooltip-Border",
}

local BLIZZARD_FILES = {
    "Interface\\TargetingFrame\\UI-StatusBar",
    "Interface\\Tooltips\\UI-Tooltip-Border",
}

local BLIZZARD_ATLASES = {
    "!ui-frame-metal-edgeleft-c60-2x",
    "!ui-frame-metal-edgeright-c60-2x",
    "_128-redbutton-center-c60",
    "_128-redbutton-center-disabled-c60",
    "_ui-frame-metal-edgebottom-c60-2x",
    "_ui-frame-metal-edgetop-c60-2x",
    "128-redbutton-left-c60",
    "128-redbutton-left-disabled-c60",
    "128-redbutton-minus-c60",
    "128-redbutton-plus-c60",
    "128-redbutton-right-c60",
    "128-redbutton-right-disabled-c60",
    "bank-divider-c60-2x",
    "bank-frame-background-c60",
    "common-button-list-small-c60-2x",
    "common-button-list-small-selected-c60-2x",
    "common-button-tertiary-normal-small-c60-2x",
    "common-button-tertiary-selected-small-c60-2x",
    "common-dropdown-a-button-c60-2x",
    "common-dropdown-b-button-c60-2x",
    "common-dropdown-textholder-c60-2x",
    "common-insideframe-c60-2x",
    "common-internaltab-c60-2x",
    "common-internaltab-selected-c60-2x",
    "common-stat-bar-heavy-bg-c60-2x",
    "heavybronze-frame-background-c60",
    "ui-frame-metal-cornerbottomleft-c60-2x",
    "ui-frame-metal-cornerbottomright-c60-2x",
    "ui-frame-metal-cornertopleft-c60-2x",
    "ui-frame-metal-cornertopright-c60-2x",
}

-- The client's answer for each atlas: a file and where the atlas sits in it.
local ATLASES = {}
for _, name in ipairs(BLIZZARD_ATLASES) do
    ATLASES[name] = { file = "Interface\\Atlas\\" .. name, leftTexCoord = 0.1, rightTexCoord = 0.9,
        topTexCoord = 0.2, bottomTexCoord = 0.8 }
end

-- Every file and atlas a theme's art names.
local function used(ns, key)
    local files, atlases = {}, {}
    local function file(f) if type(f) == "string" then files[f] = true end end
    ns.Theme:SetTheme(key)
    for _, path in ipairs(ART_PATHS) do
        local art = ns.Theme:Get(path)
        ok(type(art) == "table", key .. " " .. path)
        for _, part in ipairs(art.parts) do
            file(part.file)
            if part.atlas then atlases[part.atlas] = true end
        end
        if art.backdrop then file(art.backdrop.bgFile); file(art.backdrop.edgeFile) end
    end
    local button = ns.Theme:Get("controls.compactArt")
    for _, f in ipairs({ "collapse", "expand", "highlight" }) do
        if button[f] then
            if button.atlas then atlases[button[f]] = true else file(button[f]) end
        end
    end
    file(ns.Theme:Get("frame.chartArt").barTexture)
    local fl, al = {}, {}
    for f in pairs(files) do fl[#fl + 1] = f end
    for a in pairs(atlases) do al[#al + 1] = a end
    table.sort(fl); table.sort(al)
    return fl, al
end

local function sameList(got, want, msg)
    local w = {}
    for i, v in ipairs(want) do w[i] = v end
    table.sort(w)
    eq(table.concat(got, "\n"), table.concat(w, "\n"), msg)
end

---------------------------------------------------------------------------
-- 1. Who has art
---------------------------------------------------------------------------
test("only Classic and Blizzard have art; every other theme reads false for each new path", function()
    local ns = boot()
    local list = ns.Theme:List()
    eq(#list > 10, true)
    for _, entry in ipairs(list) do
        ns.Theme:SetTheme(entry.key)
        local has = entry.key == "classic" or entry.key == "blizzard"
        for _, path in ipairs(ART_PATHS) do
            if has then
                eq(type(ns.Theme:Get(path)), "table", entry.key .. " " .. path)
                ok(#ns.Theme:Get(path).parts > 0, entry.key .. " " .. path .. " parts")
            else
                eq(ns.Theme:Get(path), false, entry.key .. " " .. path)
            end
        end
        if has then
            eq(type(ns.Theme:Get("frame.chartArt").barTexture), "string", entry.key .. " chart texture")
            eq(ns.Theme:Get("frame.chartArt").barAlpha, 0.92, entry.key .. " bar alpha")
            eq(type(ns.Theme:Get("controls.compactArt")), "table", entry.key .. " compact button")
        else
            eq(ns.Theme:Get("controls.compactArt"), false, entry.key .. " compact button")
        end
        eq(ns.Theme:Get("bars.alpha.normal"), 0.72, entry.key .. " plain bar alpha")
    end
    eq(ns.Themes.default.frame.topBand, false)
    eq(type(ns.Themes.blizzard.frame.topBand), "table")
end)

---------------------------------------------------------------------------
-- 2. The files and atlases
---------------------------------------------------------------------------
test("Classic and Blizzard draw only the listed files and atlases", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    local files, atlases = used(ns, "classic")
    sameList(files, CLASSIC_FILES, "Classic files")
    eq(#atlases, 0)
    files, atlases = used(ns, "blizzard")
    sameList(files, BLIZZARD_FILES, "Blizzard files")
    sameList(atlases, BLIZZARD_ATLASES, "Blizzard atlases")
    eq(#CLASSIC_FILES, 17)
    eq(#BLIZZARD_ATLASES, 30)
end)

test("every art the two themes ship is good to the engine, given the atlases", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    for _, key in ipairs({ "classic", "blizzard" }) do
        ns.Theme:SetTheme(key)
        for _, path in ipairs(ART_PATHS) do ok(ns.Theme:ArtSpec(path), key .. " " .. path) end
    end
    -- And Blizzard's, with no atlases known, is not.
    mock.atlases = nil
    ns.Theme:ApplyTheme() -- art is checked once per theme change
    for _, path in ipairs(ART_PATHS) do eq(ns.Theme:ArtSpec(path), nil, "blizzard without atlases " .. path) end
    ns.Theme:SetTheme("default")
    for _, path in ipairs(ART_PATHS) do eq(ns.Theme:ArtSpec(path), nil, "default " .. path) end
end)

---------------------------------------------------------------------------
-- 3. ArtSpec
---------------------------------------------------------------------------
local function sampleTheme(ns, art)
    TacoSeshThemes.test = { name = "Test", frame = { sample = art } }
    ns.Theme:SetTheme("test")
end

local GOOD = { parts = { { color = { 1, 0, 0, 1 } } } }

local BAD = {
    { "a string", "art" }, { "a number", 5 }, { "true", true }, { "no parts", {} }, { "empty parts", { parts = {} } },
    { "parts is not a list", { parts = 3 } },
    { "a part that is not a table", { parts = { 3 } } },
    { "a part without a source", { parts = { {} } } },
    { "a color that is not one", { parts = { { color = "nope" } } } },
    { "a file without a size", { parts = { { file = "F" } } } },
    { "a file with a size of nothing", { parts = { { file = "F", size = { 0, 8 } } } } },
    { "a file that is empty", { parts = { { file = "", size = { 8, 8 } } } } },
    { "an atlas the client doesn't know", { parts = { { atlas = "unknown", size = { 8, 8 } } } } },
    { "an atlas without a size", { parts = { { atlas = "known" } } } },
    { "a size that is not numbers", { parts = { { atlas = "known", size = { "a", 8 } } } } },
    { "a backdrop that is not a table", { parts = { { color = "ffffff" } }, backdrop = "x" } },
    { "one bad part among good ones", { parts = { { color = "ffffff" }, { file = "F" }, { color = "000000" } } } },
}

test("ArtSpec is nil for anything that isn't a whole art, and Skin then draws plain", function()
    local ns = boot(function(m) m.atlases = { known = ATLASES[BLIZZARD_ATLASES[1]] } end)
    eq(ns.Theme:ArtSpec("frame.sample"), nil, "not in the theme at all")
    for _, case in ipairs(BAD) do
        sampleTheme(ns, case[2])
        eq(ns.Theme:ArtSpec("frame.sample"), nil, case[1])
        local f, plain = CreateFrame("Frame"), CreateFrame("Frame")
        plain:SetAlpha(0.3)
        eq(ns.Theme:Skin(f, "s", "frame.sample", { plain }), nil, case[1] .. " (Skin)")
        eq(plain._alpha, 0.3, case[1] .. ": the plain drawing stays as it was")
        eq(#rawget(f, "_art").s, 0, case[1] .. ": nothing drawn")
    end
    sampleTheme(ns, GOOD)
    eq(ns.Theme:ArtSpec("frame.sample"), GOOD)
    TacoSeshThemes.test = nil
end)

test("ArtSpec checks atlases with the client, and survives it failing", function()
    local ns = boot(function(m) m.atlases = { known = { file = "F", leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 } } end)
    -- The answer is kept until the theme is applied again.
    local function spec() ns.Theme:ApplyTheme(); return ns.Theme:ArtSpec("frame.sample") end
    local art = { parts = { { atlas = "known", size = { 8, 8 } } } }
    sampleTheme(ns, art)
    eq(spec(), art)
    mock.atlases.known.file, mock.atlases.known.filename = nil, "G" -- the other spelling
    eq(spec(), art, "filename")
    mock.atlases.known.filename = nil
    eq(spec(), nil, "no file")
    mock.atlases.known.file, mock.atlases.known.leftTexCoord = "F", nil
    eq(spec(), nil, "no texture coordinates")
    mock.atlases.known.leftTexCoord = 0
    eq(spec(), art)
    _G.C_Texture.GetAtlasInfo = function() error("the client is broken") end
    eq(spec(), nil, "GetAtlasInfo erroring")
    _G.C_Texture = nil
    eq(spec(), nil, "no C_Texture")
    _G.C_Texture = {}
    eq(spec(), nil, "no GetAtlasInfo")
    -- Files need no client at all.
    sampleTheme(ns, { parts = { { file = "F", size = { 8, 8 } } } })
    ok(ns.Theme:ArtSpec("frame.sample"))
    TacoSeshThemes.test = nil
end)

test("Skin draws plain with a missing path, and Backdrop falls back", function()
    local ns = boot()
    local f, plain = CreateFrame("Frame"), CreateFrame("Frame")
    sampleTheme(ns, GOOD)
    eq(ns.Theme:Skin(f, "s", "frame.sample", { plain }) ~= nil, true)
    eq(plain._alpha, 0)
    eq(#rawget(f, "_art").s, 1); eq(rawget(f, "_art").s[1]:IsShown(), true)
    eq(ns.Theme:Skin(f, "s", nil, { plain }), nil)
    eq(plain._alpha, 1); eq(rawget(f, "_art").s[1]:IsShown(), false)

    -- Backdrop: no good art draws the plain backdrop, and no path at all draws none.
    local b = CreateFrame("Frame")
    ns.Theme:Backdrop(b, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.sample")
    eq(b._backdrop, nil, "good art without a backdrop: none")
    sampleTheme(ns, { parts = {} })
    ns.Theme:Backdrop(b, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.sample")
    eq(b._backdrop.edgeSize, 12)
    nearList(b._backdropColor, { 0, 0, 0, 0.7 })
    local c = CreateFrame("Frame")
    ns.Theme:Backdrop(c, nil, nil, nil, "frame.sample")
    eq(c._backdrop, nil); eq(c._backdropColor, nil, "no colors for no backdrop")
    TacoSeshThemes.test = nil
end)

test("an art's backdrop is drawn with its colors, or none when it has none", function()
    local ns = boot()
    local bd = { bgFile = "B", edgeFile = "E", edgeSize = 9 }
    sampleTheme(ns, { parts = { { color = "ffffff" } }, backdrop = bd, backdropColor = { 0.5, 0.6, 0.7, 0.8 }, backdropBorder = "ff0000" })
    local f = CreateFrame("Frame")
    ns.Theme:Backdrop(f, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.sample")
    eq(f._backdrop, bd)
    nearList(f._backdropColor, { 0.5, 0.6, 0.7, 0.8 }); nearList(f._backdropBorder, { 1, 0, 0, 1 })
    sampleTheme(ns, { parts = { { color = "ffffff" } }, backdrop = bd, backdropColor = 7 })
    ns.Theme:Backdrop(f, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.sample")
    nearList(f._backdropColor, { 1, 1, 1, 1 }, "a broken color is white"); nearList(f._backdropBorder, { 1, 1, 1, 1 })
    sampleTheme(ns, { parts = { { color = "ffffff" } } })
    local g = CreateFrame("Frame")
    g.SetBackdropColor = function() error("no colors for no backdrop") end
    g.SetBackdropBorderColor = g.SetBackdropColor
    ns.Theme:Backdrop(g, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.sample")
    eq(g._backdrop, nil)
    TacoSeshThemes.test = nil
end)

---------------------------------------------------------------------------
-- 4. Geometry
---------------------------------------------------------------------------
-- Draws `art` on a fresh frame against a fresh anchor, under a test theme.
local function draw(art, atlases)
    local ns = boot(function(m) m.atlases = atlases end)
    sampleTheme(ns, art)
    local f, anchor = CreateFrame("Frame"), CreateFrame("Frame")
    local spec = ns.Theme:Skin(f, "s", "frame.sample", { CreateFrame("Frame") }, anchor)
    TacoSeshThemes.test = nil
    return { ns = ns, f = f, anchor = anchor, spec = spec, list = rawget(f, "_art").s }
end

test("a color part is stretched over its anchor, grown by out", function()
    local d = draw({ parts = { { color = { 0.1, 0.2, 0.3, 0.4 }, out = { 1, 2, 3, 4 }, layer = "ARTWORK", sub = -1 } } })
    local t = d.list[1]
    eq(#d.list, 1)
    pointIs(t, 1, "TOPLEFT", d.anchor, "TOPLEFT", -1, 3)
    pointIs(t, 2, "BOTTOMRIGHT", d.anchor, "BOTTOMRIGHT", 2, -4)
    eq(#t._points, 2)
    nearList(t._color, { 0.1, 0.2, 0.3, 0.4 }); nearList(t._vertex, { 1, 1, 1, 1 }); nearList(t._texCoord, { 0, 1, 0, 1 })
    eq(t._blend, "BLEND"); eq(t._layer, "ARTWORK"); eq(t._sub, -1)
    d = draw({ parts = { { color = "ff8000", out = { -5, -5, -5, -5 } } } })
    t = d.list[1]
    pointIs(t, 1, "TOPLEFT", d.anchor, "TOPLEFT", 5, -5)
    pointIs(t, 2, "BOTTOMRIGHT", d.anchor, "BOTTOMRIGHT", -5, 5)
    eq(t._layer, "BACKGROUND"); eq(t._sub, 2, "the default layer")
    nearList(t._color, { 1, 128 / 255, 0, 1 })
    d = draw({ parts = { { color = { 1, 1, 1, 1 }, add = true } } })
    eq(d.list[1]._blend, "ADD")
end)

test("a file part is cropped in pixels of its source, tinted and flipped", function()
    local d = draw({ parts = { { file = "F", size = { 128, 32 }, crop = { 6, 122, 0, 32 }, flipV = true, tint = { 0.5, 0.25, 1, 0.75 } } } })
    local t = d.list[1]
    eq(t._texture, "F")
    nearList(t._texCoord, { 6 / 128, 122 / 128, 1, 0 }, "flipV swaps top and bottom")
    nearList(t._vertex, { 0.5, 0.25, 1, 0.75 })
    d = draw({ parts = { { file = "F", size = { 100, 50 }, crop = { 10, 90, 5, 45 }, flipH = true } } })
    nearList(d.list[1]._texCoord, { 0.9, 0.1, 0.1, 0.9 }, "flipH swaps left and right")
    d = draw({ parts = { { file = "F", size = { 100, 50 } } } })
    nearList(d.list[1]._texCoord, { 0, 1, 0, 1 }, "the whole image")
    d = draw({ parts = { { file = "F", size = { 32, 32 }, crop = { 3, 29, 3, 29 }, turn = true,
        p1 = { "RIGHT", "RIGHT", -2, 0 }, w = 18, h = 18, layer = "ARTWORK" } } })
    local t2 = d.list[1]
    -- A quarter turn: the eight numbers of the top edge, upper left, lower left, upper right, lower right.
    nearList(t2._texCoord, { 3 / 32, 29 / 32, 29 / 32, 29 / 32, 3 / 32, 3 / 32, 29 / 32, 3 / 32 }, "turn")
    pointIs(t2, 1, "RIGHT", d.anchor, "RIGHT", -2, 0)
    eq(#t2._points, 1); eq(t2._width, 18); eq(t2._height, 18)
end)

test("an atlas crop is mapped into the atlas's range, not its own pixels", function()
    local d = draw({ parts = { { atlas = "a", size = { 100, 100 }, crop = { 10, 60, 20, 40 } } } },
        { a = { file = "AF", leftTexCoord = 0.5, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 0.25, width = 7, height = 9 } })
    local t = d.list[1]
    eq(t._texture, "AF")
    nearList(t._texCoord, { 0.55, 0.8, 0.05, 0.1 })
    d = draw({ parts = { { atlas = "a", size = { 100, 100 } } } }, { a = { filename = "BF", leftTexCoord = 0.5, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 0.25 } })
    eq(d.list[1]._texture, "BF")
    nearList(d.list[1]._texCoord, { 0.5, 1, 0, 0.25 })
end)

test("p1 and p2, p1 with a size, and p1 with one size and p2", function()
    local d = draw({ parts = { { color = "ffffff", p1 = { "TOPLEFT", "TOPLEFT", 3, -4 }, p2 = { "BOTTOMRIGHT", "TOPRIGHT", -3, -24 } } } })
    local t = d.list[1]
    pointIs(t, 1, "TOPLEFT", d.anchor, "TOPLEFT", 3, -4); pointIs(t, 2, "BOTTOMRIGHT", d.anchor, "TOPRIGHT", -3, -24)
    eq(t._width, nil); eq(t._height, nil)
    d = draw({ parts = { { color = "ffffff", p1 = { "TOPLEFT", "TOPLEFT", 0, 0 }, p2 = { "BOTTOMLEFT", "BOTTOMLEFT", 0, 0 }, w = 25.8 } } })
    eq(d.list[1]._width, 25.8); eq(d.list[1]._height, nil); eq(#d.list[1]._points, 2)
    d = draw({ parts = { { color = "ffffff", p1 = { "TOPLEFT", "TOPLEFT", 0, 0 }, p2 = { "TOPRIGHT", "TOPRIGHT", 0, 0 }, h = 40 } } })
    eq(d.list[1]._height, 40); eq(d.list[1]._width, nil)
    d = draw({ parts = { { color = "ffffff", p1 = { "CENTER", "CENTER", 1, 2 }, w = 9, h = 7 } } })
    pointIs(d.list[1], 1, "CENTER", d.anchor, "CENTER", 1, 2); eq(d.list[1]._width, 9); eq(d.list[1]._height, 7); eq(#d.list[1]._points, 1)
    -- One point without a size can't place anything: the part is stretched instead.
    d = draw({ parts = { { color = "ffffff", p1 = { "CENTER", "CENTER", 1, 2 } } } })
    eq(#d.list[1]._points, 2); eq(d.list[1]._points[1][1], "TOPLEFT")
    -- A point name the client doesn't know is not used.
    d = draw({ parts = { { color = "ffffff", p1 = { "SIDEWAYS", "TOP", 1, 2 }, w = 5, h = 5 } } })
    eq(#d.list[1]._points, 2); eq(d.list[1]._points[1][1], "TOPLEFT")
end)

test("a 3-slice has caps of cut pixels drawn cut * scale wide and a stretched middle", function()
    local d = draw({ parts = { { file = "F", size = { 128, 32 }, crop = { 0, 80, 0, 22 }, cut = 12, scale = 1, out = { 1, 1, 1, 1 } } } })
    eq(#d.list, 3)
    local l, m, r = d.list[1], d.list[2], d.list[3]
    pointIs(l, 1, "TOPLEFT", d.anchor, "TOPLEFT", -1, 1); pointIs(l, 2, "BOTTOMLEFT", d.anchor, "BOTTOMLEFT", -1, -1)
    eq(l._width, 12); nearList(l._texCoord, { 0, 12 / 128, 0, 22 / 32 })
    pointIs(m, 1, "TOPLEFT", d.anchor, "TOPLEFT", 11, 1); pointIs(m, 2, "BOTTOMRIGHT", d.anchor, "BOTTOMRIGHT", -11, -1)
    nearList(m._texCoord, { 12 / 128, 68 / 128, 0, 22 / 32 })
    pointIs(r, 1, "TOPRIGHT", d.anchor, "TOPRIGHT", 1, 1); pointIs(r, 2, "BOTTOMRIGHT", d.anchor, "BOTTOMRIGHT", 1, -1)
    eq(r._width, 12); nearList(r._texCoord, { 68 / 128, 80 / 128, 0, 22 / 32 })
    for _, t in ipairs(d.list) do eq(t._texture, "F") end

    d = draw({ parts = { { file = "F", size = { 128, 32 }, cut = 10, scale = 0.5 } } })
    eq(d.list[1]._width, 5); eq(d.list[3]._width, 5)
    nearList(d.list[2]._texCoord, { 10 / 128, 118 / 128, 0, 1 })
end)

test("caps of different widths, and a flipped image keeps the cut in screen order", function()
    local atlas = { a = { file = "AF", leftTexCoord = 0.2, rightTexCoord = 0.7, topTexCoord = 0.1, bottomTexCoord = 0.5 } }
    local function u(x) return 0.2 + 0.5 * x / 194 end
    local d = draw({ parts = { { atlas = "a", size = { 194, 52 }, cut = { 24, 60 }, scale = 0.5, out = { 4, 4, 2, 2 } } } }, atlas)
    eq(d.list[1]._width, 12); eq(d.list[3]._width, 30)
    nearList(d.list[1]._texCoord, { u(0), u(24), 0.1, 0.5 })
    nearList(d.list[2]._texCoord, { u(24), u(134), 0.1, 0.5 })
    nearList(d.list[3]._texCoord, { u(134), u(194), 0.1, 0.5 })
    d = draw({ parts = { { atlas = "a", size = { 194, 52 }, cut = { 60, 24 }, scale = 0.5, flipH = true, out = { 4, 4, 2, 2 } } } }, atlas)
    eq(d.list[1]._width, 30, "the left cap is 60 pixels wide on screen"); eq(d.list[3]._width, 12)
    nearList(d.list[1]._texCoord, { u(194), u(134), 0.1, 0.5 }, "the source's right end, mirrored")
    nearList(d.list[2]._texCoord, { u(134), u(24), 0.1, 0.5 })
    nearList(d.list[3]._texCoord, { u(24), u(0), 0.1, 0.5 })
end)

test("a 3-slice with one point and a size puts each slice by that point", function()
    local d = draw({ parts = { { file = "F", size = { 512, 128 }, crop = { 120, 392, 5, 77 }, cut = 43, scale = 26 / 72,
        p1 = { "TOP", "TOP", 0, 11 }, w = 108, h = 26, layer = "ARTWORK", sub = 1 } } })
    eq(#d.list, 3)
    local cap = 43 * 26 / 72
    local l, m, r = d.list[1], d.list[2], d.list[3]
    pointIs(l, 1, "TOP", d.anchor, "TOP", (cap - 108) / 2, 11); eq(#l._points, 1)
    near(l._width, cap); eq(l._height, 26)
    pointIs(m, 1, "TOP", d.anchor, "TOP", 0, 11); near(m._width, 108 - 2 * cap)
    pointIs(r, 1, "TOP", d.anchor, "TOP", (108 - cap) / 2, 11); near(r._width, cap)
    nearList(l._texCoord, { 120 / 512, (120 + 43) / 512, 5 / 128, 77 / 128 })
    nearList(r._texCoord, { (392 - 43) / 512, 392 / 512, 5 / 128, 77 / 128 })
    eq(l._layer, "ARTWORK"); eq(l._sub, 1)
end)

test("a 9-slice has corners of margin pixels drawn margin * scale square", function()
    local d = draw({ parts = { { file = "F", size = { 214, 214 }, margin = 50, scale = 0.5, out = { 2, 2, 1, 3 } } } })
    eq(#d.list, 9)
    local a = d.anchor
    local tl, tm, tr, ml, mid, mr, bl, bm, br = unpack(d.list)
    pointIs(tl, 1, "TOPLEFT", a, "TOPLEFT", -2, 1); eq(tl._width, 25); eq(tl._height, 25)
    nearList(tl._texCoord, { 0, 50 / 214, 0, 50 / 214 })
    pointIs(tm, 1, "TOPLEFT", a, "TOPLEFT", 23, 1); pointIs(tm, 2, "TOPRIGHT", a, "TOPRIGHT", -23, 1); eq(tm._height, 25)
    nearList(tm._texCoord, { 50 / 214, 164 / 214, 0, 50 / 214 })
    pointIs(tr, 1, "TOPRIGHT", a, "TOPRIGHT", 2, 1); eq(tr._width, 25)
    nearList(tr._texCoord, { 164 / 214, 1, 0, 50 / 214 })
    pointIs(ml, 1, "TOPLEFT", a, "TOPLEFT", -2, -24); pointIs(ml, 2, "BOTTOMLEFT", a, "BOTTOMLEFT", -2, 22); eq(ml._width, 25)
    pointIs(mid, 1, "TOPLEFT", a, "TOPLEFT", 23, -24); pointIs(mid, 2, "BOTTOMRIGHT", a, "BOTTOMRIGHT", -23, 22)
    nearList(mid._texCoord, { 50 / 214, 164 / 214, 50 / 214, 164 / 214 })
    pointIs(mr, 1, "TOPRIGHT", a, "TOPRIGHT", 2, -24); pointIs(mr, 2, "BOTTOMRIGHT", a, "BOTTOMRIGHT", 2, 22)
    pointIs(bl, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", -2, -3); eq(bl._height, 25)
    pointIs(bm, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", 23, -3); pointIs(bm, 2, "BOTTOMRIGHT", a, "BOTTOMRIGHT", -23, -3)
    nearList(bm._texCoord, { 50 / 214, 164 / 214, 164 / 214, 1 })
    pointIs(br, 1, "BOTTOMRIGHT", a, "BOTTOMRIGHT", 2, -3)
    nearList(br._texCoord, { 164 / 214, 1, 164 / 214, 1 })
end)

test("an edge strip is eight pieces of n units, the top and bottom turned", function()
    local d = draw({ parts = { { file = "E", size = { 128, 16 }, edge = 10, tint = { 0.8, 0.8, 0.8 }, out = { 1, 2, 3, 4 } } } })
    eq(#d.list, 8)
    local a = d.anchor
    local left, right, top, bottom, tl, tr, bl, br = unpack(d.list)
    pointIs(left, 1, "TOPLEFT", a, "TOPLEFT", -1, -7); pointIs(left, 2, "BOTTOMLEFT", a, "BOTTOMLEFT", -1, 6); eq(left._width, 10)
    nearList(left._texCoord, { 0, 1 / 8, 0, 1 })
    pointIs(right, 1, "TOPRIGHT", a, "TOPRIGHT", 2, -7); pointIs(right, 2, "BOTTOMRIGHT", a, "BOTTOMRIGHT", 2, 6)
    nearList(right._texCoord, { 1 / 8, 2 / 8, 0, 1 })
    pointIs(top, 1, "TOPLEFT", a, "TOPLEFT", 9, 3); pointIs(top, 2, "TOPRIGHT", a, "TOPRIGHT", -8, 3); eq(top._height, 10)
    nearList(top._texCoord, { 2 / 8, 1, 3 / 8, 1, 2 / 8, 0, 3 / 8, 0 }, "top")
    pointIs(bottom, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", 9, -4); pointIs(bottom, 2, "BOTTOMRIGHT", a, "BOTTOMRIGHT", -8, -4)
    nearList(bottom._texCoord, { 3 / 8, 1, 4 / 8, 1, 3 / 8, 0, 4 / 8, 0 }, "bottom")
    pointIs(tl, 1, "TOPLEFT", a, "TOPLEFT", -1, 3); eq(tl._width, 10); eq(tl._height, 10)
    nearList(tl._texCoord, { 4 / 8, 5 / 8, 0, 1 })
    pointIs(tr, 1, "TOPRIGHT", a, "TOPRIGHT", 2, 3); nearList(tr._texCoord, { 5 / 8, 6 / 8, 0, 1 })
    pointIs(bl, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", -1, -4); nearList(bl._texCoord, { 6 / 8, 7 / 8, 0, 1 })
    pointIs(br, 1, "BOTTOMRIGHT", a, "BOTTOMRIGHT", 2, -4); nearList(br._texCoord, { 7 / 8, 1, 0, 1 })
    for _, t in ipairs(d.list) do eq(t._texture, "E"); nearList(t._vertex, { 0.8, 0.8, 0.8, 1 }) end
end)

test("the ring of metal pieces follows the frame's corners, in one piece per edge or in several", function()
    local atlases = {}
    for name in pairs(ATLASES) do atlases[name] = ATLASES[name] end
    local ns = boot(function(m) m.atlases = atlases end)
    ns.Theme:SetTheme("blizzard")
    local function metalOf(path) -- the pieces of the last part, on a fresh frame
        local f, anchor = CreateFrame("Frame"), CreateFrame("Frame")
        local spec = ns.Theme:Skin(f, "s", path, nil, anchor)
        return rawget(f, "_art").s, anchor, spec
    end
    local list, a, spec = metalOf("frame.liveArt")
    local z = 0.95 / 2
    local pieces = {}
    for _, t in ipairs(list) do if t._layer == "BORDER" then pieces[#pieces + 1] = t end end
    eq(#pieces, 8, "eight metal pieces, one per corner and edge")
    -- Corners: one point and a size, sized from the 60 x 100 (or 40) pixels they show.
    local tl, tr, et, bl, br, eb, el, er
    for _, t in ipairs(pieces) do
        local p = t._points[1]
        if #t._points == 1 and p[1] == "TOPLEFT" then tl = t
        elseif #t._points == 1 and p[1] == "TOPRIGHT" then tr = t
        elseif #t._points == 1 and p[1] == "BOTTOMLEFT" then bl = t
        elseif #t._points == 1 and p[1] == "BOTTOMRIGHT" then br = t
        elseif t._points[1][1] == "TOPLEFT" and t._points[2][1] == "TOPRIGHT" then et = t
        elseif t._points[1][1] == "BOTTOMLEFT" and t._points[2][1] == "BOTTOMRIGHT" then eb = t
        elseif t._points[1][1] == "TOPLEFT" then el = t
        else er = t end
    end
    ok(tl and tr and et and bl and br and eb and el and er, "each piece is placed")
    pointIs(tl, 1, "TOPLEFT", a, "TOPLEFT", -25 * z, 26 * z); near(tl._width, 60 * z); near(tl._height, 100 * z)
    pointIs(tr, 1, "TOPRIGHT", a, "TOPRIGHT", 5 * z, 26 * z)
    pointIs(bl, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", -25 * z, -13 * z); near(bl._height, 40 * z)
    pointIs(br, 1, "BOTTOMRIGHT", a, "BOTTOMRIGHT", 5 * z, -13 * z)
    pointIs(et, 1, "TOPLEFT", a, "TOPLEFT", (-25 + 60) * z, 26 * z); pointIs(et, 2, "TOPRIGHT", a, "TOPRIGHT", (5 - 60) * z, 26 * z)
    near(et._height, 100 * z)
    pointIs(eb, 1, "BOTTOMLEFT", a, "BOTTOMLEFT", (-25 + 60) * z, -13 * z); near(eb._height, 40 * z)
    pointIs(el, 1, "TOPLEFT", a, "TOPLEFT", -25 * z, (26 - 100) * z); pointIs(el, 2, "BOTTOMLEFT", a, "BOTTOMLEFT", -25 * z, (-13 + 40) * z)
    near(el._width, 60 * z)
    pointIs(er, 1, "TOPRIGHT", a, "TOPRIGHT", 5 * z, (26 - 100) * z)
    -- The atlas's own range, 0.1 to 0.9, holds the 190 x 190 corner: its first 60 x 100 pixels.
    nearList(tl._texCoord, { 0.1, 0.1 + 0.8 * 60 / 190, 0.2, 0.2 + 0.6 * 100 / 190 })
    nearList(tr._texCoord, { 0.1 + 0.8 * 130 / 190, 0.9, 0.2, 0.2 + 0.6 * 100 / 190 })
    nearList(bl._texCoord, { 0.1, 0.1 + 0.8 * 60 / 190, 0.2 + 0.6 * 160 / 200, 0.8 })
    nearList(et._texCoord, { 0.1, 0.9, 0.2, 0.2 + 0.6 * 100 / 190 })
    nearList(el._texCoord, { 0.1, 0.1 + 0.8 * 60 / 190, 0.2, 0.8 })
    eq(tl._texture, "Interface\\Atlas\\ui-frame-metal-cornertopleft-c60-2x")
    ok(spec, "the art is good")

    -- With a size: the top and bottom edges are six pieces and the sides four, each the whole 256 pixels.
    list, a = metalOf("frame.historyArt")
    local z1 = 0.5
    local tops, sides, bottoms = {}, {}, {}
    for _, t in ipairs(list) do
        if t._layer == "BORDER" and #t._points == 1 and t._width and t._height then
            if t._texture:find("edgetop") then tops[#tops + 1] = t
            elseif t._texture:find("edgebottom") then bottoms[#bottoms + 1] = t
            elseif t._texture:find("edgeleft") or t._texture:find("edgeright") then sides[#sides + 1] = t end
        end
    end
    eq(#tops, 6); eq(#bottoms, 6); eq(#sides, 8, "four on each side")
    local width = (820 + 25 * z1 + 5 * z1) - 2 * 60 * z1
    near(tops[1]._width, width / 6); pointIs(tops[1], 1, "TOPLEFT", a, "TOPLEFT", (-25 + 60) * z1, 26 * z1)
    pointIs(tops[2], 1, "TOPLEFT", a, "TOPLEFT", (-25 + 60) * z1 + width / 6, 26 * z1)
    nearList(tops[1]._texCoord, { 0.1, 0.9, 0.2, 0.2 + 0.6 * 100 / 190 }, "each piece shows the whole width")
    local height = (532 + 26 * z1 + 13 * z1) - (100 + 40) * z1
    near(sides[1]._height, height / 4); near(sides[1]._width, 60 * z1)
    ns.Theme:SetTheme("default")
    TacoSeshThemes.test = nil
end)

test("the slot's textures are pooled, reused with everything set again, and hidden when unused", function()
    local ns = boot()
    local f, anchor, plain = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
    local plainList = { plain }
    sampleTheme(ns, { parts = { { file = "F", size = { 8, 8 }, cut = 2, scale = 1, add = true, tint = { 0.2, 0.3, 0.4, 0.5 }, layer = "OVERLAY", sub = 3 },
        { color = "112233" } } })
    ns.Theme:Skin(f, "s", "frame.sample", plainList, anchor)
    local list = rawget(f, "_art").s
    eq(#list, 4)
    local first, second = list[1], list[2]
    eq(first._blend, "ADD"); nearList(first._vertex, { 0.2, 0.3, 0.4, 0.5 }); eq(first._layer, "OVERLAY")
    sampleTheme(ns, { parts = { { color = "ff0000", out = { 1, 1, 1, 1 } } } })
    ns.Theme:Skin(f, "s", "frame.sample", plainList, anchor)
    eq(rawget(f, "_art").s, list); eq(#list, 4, "the pool only grows")
    eq(list[1], first); eq(list[2], second)
    eq(first:IsShown(), true); eq(second:IsShown(), false); eq(list[3]:IsShown(), false); eq(list[4]:IsShown(), false)
    eq(first._blend, "BLEND"); nearList(first._vertex, { 1, 1, 1, 1 }); nearList(first._texCoord, { 0, 1, 0, 1 })
    nearList(first._color, { 1, 0, 0, 1 }); eq(first._layer, "BACKGROUND"); eq(first._sub, 2)
    eq(#first._points, 2); pointIs(first, 1, "TOPLEFT", anchor, "TOPLEFT", -1, 1)
    eq(plain._alpha, 0)
    -- A texture that was a color is a file again.
    sampleTheme(ns, { parts = { { file = "G", size = { 8, 8 } } } })
    ns.Theme:Skin(f, "s", "frame.sample", plainList, anchor)
    eq(first._texture, "G"); nearList(first._vertex, { 1, 1, 1, 1 })
    ns.Theme:Skin(f, "s", nil, plainList, anchor)
    eq(first:IsShown(), false); eq(plain._alpha, 1)
    -- Two slots on one frame don't share textures.
    sampleTheme(ns, GOOD)
    ns.Theme:Skin(f, "other", "frame.sample", nil, anchor)
    ok(rawget(f, "_art").other[1] ~= first)
    TacoSeshThemes.test = nil
end)

test("Skin draws again only when the theme, the art or the anchor changed", function()
    local ns = boot()
    local f, anchor, anchor2 = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
    local plain = { CreateFrame("Frame") }
    sampleTheme(ns, { parts = { { file = "F", size = { 8, 8 } } } })
    ns.Theme:Skin(f, "s", "frame.sample", plain, anchor)
    local t, sets = rawget(f, "_art").s[1], 0
    t.SetTexture = function(self, path) sets = sets + 1; self._texture = path end
    for _ = 1, 3 do ns.Theme:Skin(f, "s", "frame.sample", plain, anchor) end
    eq(sets, 0, "the same art, anchor and theme")
    ns.Theme:Skin(f, "s", "frame.sample", plain, anchor2)
    eq(sets, 1, "another anchor")
    pointIs(t, 1, "TOPLEFT", anchor2, "TOPLEFT", 0, 0)
    ns.Theme:Skin(f, "s", "frame.sample", plain, anchor2)
    eq(sets, 1)
    local revision = ns.Theme.revision
    ns.Theme:SetTheme("test")
    ok(ns.Theme.revision > revision, "ApplyTheme raises the revision")
    eq(sets, 2, "a theme change redraws what was skinned")
    -- And the redraw reads the theme as it is then.
    TacoSeshThemes.test.frame.sample = { parts = { { file = "H", size = { 8, 8 } } } }
    ns.Theme:SetTheme("test")
    eq(t._texture, "H")
    TacoSeshThemes.test = nil
end)

---------------------------------------------------------------------------
-- 5. The live window, theme by theme
---------------------------------------------------------------------------
local AD, SG = 529, 730
local function factions(level)
    return function(m)
        m.level = level or 60
        m.atlases = ATLASES
        m.honor = { quantity = 8640, maxQuantity = 25000 }
        m.factions = {
            [AD] = { name = "Argent Dawn", standing = 5180, reaction = 5, low = 3000, high = 9000 },
            [SG] = { name = "Stormpike Guard", standing = 14400, reaction = 6, low = 9000, high = 21000 },
        }
    end
end

local function bootAs(key, setup)
    local ns = boot(setup or factions(60))
    ns.Theme:SetTheme(key)
    return ns
end

-- What each theme adds to the default window: width, side pad, top, gap, below, bottom, a
-- framed bar's pad, the button's size, the header's size (nil: untouched).
local LOOK = {
    default = { width = 220, side = 8, top = 8, gap = 0, below = 0, bottom = 0, pad = 0, button = 14 },
    classic = { width = 232, side = 14, top = 14, gap = 0, below = 3, bottom = 7, pad = 3, button = 14 },
    blizzard = { width = 228, side = 12, top = 7, gap = 9, below = 4, bottom = 5, pad = 4, button = 16, header = 12 },
}

local SCENES = {
    idle = { setup = factions(60), go = function() end },
    leveling = { setup = factions(20), go = function(ns) ns.Session:Current().played = 3600 end },
    run = { setup = factions(60), go = function(ns)
        mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "party", "Zul'Farrak", 209
        FireEvent("PLAYER_ENTERING_WORLD", false, false)
    end },
    pair = { setup = factions(60), go = function(ns)
        ns:Fire("REP", AD, "Argent Dawn", 5000)
        mock.inInstance, mock.instanceType, mock.instanceName = true, "pvp", "Alterac Valley"
        FireEvent("PLAYER_ENTERING_WORLD", false, false)
        ns.Session:Current().played = 5400
        mock.honor = { quantity = 11900, maxQuantity = 25000 }
        ns:Fire("HONOR", 2700); ns:Fire("HONOR_KILL", 41)
        ns:Fire("REP", SG, "Stormpike Guard", 1125)
    end },
}

local function scene(name, key, compact)
    local s = SCENES[name]
    local ns = boot(s.setup)
    s.go(ns)
    if compact then ns.LiveWindow:SetCompact(true) end
    ns.Theme:SetTheme(key)
    ns.LiveWindow:Refresh()
    return ns
end

for _, name in ipairs({ "idle", "leveling", "run", "pair" }) do
    for _, compact in ipairs({ false, true }) do
        test("the live window's size and places per theme: " .. name .. (compact and ", compact" or ", full"), function()
            local base = scene(name, "default", compact)
            local LW0 = base.LiveWindow
            local h0 = LW0.frame._height
            local bars0 = (LW0.bar:IsShown() and 1 or 0) + (LW0.bar2:IsShown() and 1 or 0)
            eq(LW0.frame._width, 220)
            if name == "idle" and not compact then eq(h0, 74) end
            for _, key in ipairs({ "classic", "blizzard" }) do
                local want = LOOK[key]
                local ns = scene(name, key, compact)
                local LW, L = ns.LiveWindow, ns.LiveWindow.lines
                eq(LW.frame._width, want.width, key .. " width")
                local grow = (want.top - 8) + want.gap + want.bottom + (compact and 0 or want.below) + 2 * want.pad * bars0
                eq(LW.frame._height, h0 + grow, key .. " height")
                if name == "idle" and not compact then eq(LW.frame._height, key == "classic" and 90 or 91) end
                if name == "idle" and compact then eq(LW.frame._height, 55) end
                -- The header, the time and the first row sit at the side pad.
                local header = L.header._points[1]
                if key == "classic" then
                    eq(#L.header._points, 1)
                    pointIs(L.header, 1, "CENTER", LW.frame, "TOP", 0, -2, "classic header")
                    eq(L.header._fontSize, 10)
                else
                    eq(header[1], "TOPLEFT"); eq(header[2], want.side); eq(header[3], -want.top)
                    eq(L.header._fontSize, 12, "blizzard header size")
                end
                eq(L.time._points[1][1], "TOPRIGHT"); eq(L.time._points[1][2], -want.side - want.button - 3); eq(L.time._points[1][3], -want.top)
                local at = LW.compactButton._points[1]
                eq(at[1], "TOPRIGHT"); eq(at[2], -want.side); eq(at[3], -want.top + math.floor((want.button - 10) / 2))
                if compact then
                    eq(L.compactLeft._points[1][2], want.side); eq(L.compactRight._points[1][2], -want.side - (name == "run" and 36 or 0)) -- its buttons
                    eq(L.compactLeft._points[1][3], -want.top - 14 - want.gap)
                else
                    eq(L.kills._points[1][2], want.side)
                    local anchor = L.notable._points[#L.notable._points]
                    if ns.LiveWindow.notableBesideLoot then
                        eq(#L.notable._points, 1); eq(anchor[1], "LEFT"); eq(anchor[2], L.loot); eq(anchor[3], "RIGHT"); eq(anchor[4], 6)
                    else
                        eq(anchor[1], "TOPRIGHT"); eq(anchor[2], -want.side)
                    end
                    eq(L.hero._points[1][2], want.side)
                    if LW.bar:IsShown() then
                        eq(LW.bar._points[1][2], want.side); eq(LW.bar._points[2][2], -want.side)
                    end
                    if LW.badge:IsShown() then eq(LW.badge._points[1][2], want.side - 2); eq(LW.badge._points[2][2], -want.side + 2) end
                end
                -- The compact button is always there, in the art's size.
                local b = LW.compactButton
                eq(b:IsShown(), true, key .. " button shown"); eq(b._width, want.button); eq(b._height, want.button)
                eq(b.bar:IsShown() or b.stem:IsShown(), false, key .. " no plain symbol")
                -- The clamp leaves room for what rises above the frame.
                if key == "classic" then
                    nearList(LW.frame._clampInsets, { 0, 0, 11, 0 })
                else
                    nearList(LW.frame._clampInsets or { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
                end
            end
            -- And Default: the plain symbol, no insets, the header untouched.
            eq(LW0.compactButton:IsShown(), true); eq(LW0.compactButton._width, 14); eq(LW0.compactButton._height, 14)
            eq(LW0.compactButton.bar:IsShown(), true); eq(LW0.compactButton.stem:IsShown(), compact)
            eq(LW0.frame._clampInsets, nil)
            eq(LW0.lines.header._fontSize, 10)
            P(LW0.lines.header, 1, "TOPLEFT", 8, -8)
        end)
    end
end

test("the boss list sits at the art's side pad, within the same inner width", function()
    local ns = scene("run", "classic", false)
    local rows = ns.BossList.rows
    ok(#rows > 0, "boss rows")
    eq(rows[1].frame._points[1][2], 14); eq(rows[1].frame._width, 204)
    ns.Theme:SetTheme("blizzard"); ns.LiveWindow:Refresh()
    eq(rows[1].frame._points[1][2], 12); eq(rows[1].frame._width, 204)
    ns.Theme:SetTheme("default"); ns.LiveWindow:Refresh()
    eq(rows[1].frame._points[1][2], 8); eq(rows[1].frame._width, 204)
end)

test("the window's width is set only when it changes, and the grip uses it", function()
    local ns = boot()
    local f = ns.LiveWindow.frame
    local sets = 0
    f.SetWidth = function(self, w) sets = sets + 1; self._width = w end
    ns.LiveWindow:Refresh(); ns.LiveWindow:Refresh()
    eq(sets, 0, "Default never sets it")
    ns.Theme:SetTheme("classic")
    eq(sets, 1); ns.LiveWindow:Refresh(); eq(sets, 1)
    -- Dragging the grip scales by the window's width now.
    ns.LiveWindow:StartGrip()
    mock.cursor = { 600 + 58, 500 }
    ns.LiveWindow:DragGrip()
    near(f._scale, 1.25, "58 more pixels on a 232 wide window")
    mock.cursor = { 600, 500 }; ns.LiveWindow:StopGrip()
    f.SetWidth = nil
    ns.Theme:SetTheme("default")
end)

test("the minimize button: art, an atlas, and back", function()
    local ns = bootAs("classic")
    local LW = ns.LiveWindow
    local b = LW.compactButton
    eq(b.art._texture, "Interface\\Buttons\\UI-MinusButton-Up"); eq(b.art:IsShown(), true)
    eq(b.artHighlight._texture, "Interface\\Buttons\\UI-PlusButton-Hilight"); eq(b.artHighlight:IsShown(), true)
    eq(b._width, 14)
    ns.Theme:SetTheme("blizzard")
    eq(b.art._atlas, "128-redbutton-minus-c60"); eq(b._width, 16); eq(b:IsShown(), true)
    eq(b.artHighlight:IsShown(), false, "no highlight without one")
    LW:SetCompact(true)
    eq(b.art._atlas, "128-redbutton-plus-c60")
    ns.Theme:SetTheme("classic")
    eq(b.art._texture, "Interface\\Buttons\\UI-PlusButton-Up")
    nearList(b.art._texCoord, { 0, 1, 0, 1 }, "back to a file: the atlas's coordinates are reset")
    ns.Theme:SetTheme("default")
    eq(b.art:IsShown(), false); eq(b.bar:IsShown() and b.stem:IsShown(), true); eq(b:IsShown(), true); eq(b._width, 14)
    -- Blizzard's atlas that the client doesn't know: the plain symbol.
    mock.atlases = nil
    ns.Theme:SetTheme("blizzard")
    eq(b.art:IsShown(), false); eq(b:IsShown(), true); eq(b._width, 14); eq(b.bar:IsShown(), true)
end)

---------------------------------------------------------------------------
-- 7. Blizzard without its atlases is the old Blizzard
---------------------------------------------------------------------------
test("Blizzard with no atlases known draws the plain window, layout included", function()
    local ns = boot(function(m) m.level = 60 end) -- mock.atlases is nil
    ns.Theme:SetTheme("blizzard")
    local LW, L = ns.LiveWindow, ns.LiveWindow.lines
    LW:Refresh()
    eq(LW.frame._width, 220); eq(LW.frame._height, 74)
    eq(LW.topBand:IsShown(), true, "the band")
    eq(LW.topBand:GetAlpha(), 1)
    eq(LW.compactButton:IsShown(), true)
    eq(LW.compactButton.bar:IsShown(), true); eq(LW.compactButton._width, 14)
    eq(LW.frame._backdrop.edgeSize, 8); eq(LW.frame._backdrop.bgFile, "Interface\\ChatFrame\\ChatFrameBackground")
    P(L.header, 1, "TOPLEFT", 8, -8)
    eq(LW.divider:GetAlpha(), 1); eq(LW.bar.plain[1]:GetAlpha(), 1)
    eq(#rawget(LW.frame, "_art").window, 0, "nothing drawn")
    eq(L.header._fontSize, 10)
end)

test("Blizzard draws its art as soon as the client knows the atlases", function()
    local ns = boot(function(m) m.level = 60 end)
    ns.Theme:SetTheme("blizzard")
    eq(ns.LiveWindow.frame._width, 220)
    mock.atlases = ATLASES
    ns.Theme:SetTheme("blizzard")
    eq(ns.LiveWindow.frame._width, 228)
    eq(ns.LiveWindow.topBand._alpha, 0, "the band is the plain drawing now")
    eq(ns.LiveWindow.frame._backdrop, nil, "Blizzard's art has no backdrop")
end)

---------------------------------------------------------------------------
-- The bar art, the divider and the window's own plain drawing
---------------------------------------------------------------------------
test("the bars, the divider and the window are drawn in art, and the plain drawing steps aside", function()
    local ns = bootAs("classic", factions(20))
    local LW = ns.LiveWindow
    ns.Session:Current().played = 3600
    LW:Refresh()
    local bar = LW.bar
    local list = rawget(bar, "_art").bar
    eq(#list, 1 + 3, "the fill and a three-part border")
    eq(bar.plain[1]._alpha, 0); eq(bar.plain[2]._alpha, 0)
    nearList(list[1]._color, { 0, 0, 0, 0.6 })
    eq(list[1]._layer, "BACKGROUND"); eq(list[1]._sub, 1)
    eq(list[2]._texture, "Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    eq(list[2]._layer, "OVERLAY"); eq(list[2]._sub, -1)
    pointIs(list[2], 1, "TOPLEFT", bar, "TOPLEFT", -5, 5)
    eq(list[2]._width, 16, "20 pixels of cap at 0.8")
    nearList(list[2]._texCoord, { 0, 20 / 256, 3 / 32, 29 / 32 })
    local divider = rawget(LW.frame, "_art").divider
    eq(#divider, 3); eq(LW.divider._alpha, 0)
    pointIs(divider[1], 1, "TOPLEFT", LW.divider, "TOPLEFT", -4, 1.5)
    eq(divider[1]._width, 5.25)
    local window = rawget(LW.frame, "_art").window
    eq(window[1]:IsShown(), true); eq(LW.topBand._alpha, 0)
    nearList(window[1]._color, { 0.03, 0.03, 0.05, 0.55 })
    pointIs(window[1], 1, "TOPLEFT", LW.frame, "TOPLEFT", 5, -5)
    eq(LW.frame._backdrop.bgFile, "Interface\\DialogFrame\\UI-DialogBox-Background")
    eq(LW.frame._backdrop.edgeSize, 22)
    nearList(LW.frame._backdropColor, { 1, 1, 1, 1 })
    eq(rawget(LW.frame, "_art").window[#rawget(LW.frame, "_art").window]._sub, 1)
    -- Compact: no divider art.
    LW:SetCompact(true)
    for _, t in ipairs(divider) do eq(t:IsShown(), false) end
    eq(LW.divider._alpha, 1)
    ns.Theme:SetTheme("default")
    for _, t in ipairs(list) do eq(t:IsShown(), false) end
    for _, t in ipairs(window) do eq(t:IsShown(), false) end
    eq(bar.plain[1]._alpha, 1); eq(LW.topBand._alpha, 1)
    eq(LW.frame._backdrop.bgFile, "Interface\\ChatFrame\\ChatFrameBackground")
    nearList(LW.frame._backdropBorder, { 1, 0.7, 0.3, 0.8 })
end)

---------------------------------------------------------------------------
-- 6. Nothing is left behind
---------------------------------------------------------------------------
local function fmt(v)
    if type(v) == "table" then
        if rawget(v, "_scripts") then return "<region>" end
        local out = {}
        for i = 1, #v do out[i] = fmt(v[i]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    return tostring(v)
end

local function describe(r)
    local function g(k) return rawget(r, k) end
    -- A hidden region draws nothing, so what it is set to doesn't matter.
    if g("_shown") == false then return "hidden" end
    local bd = g("_backdrop")
    local parts = {
        "w=" .. fmt(g("_width")), "h=" .. fmt(g("_height")), "pts=" .. fmt(g("_points")),
        "a=" .. fmt(g("_alpha") or 1), "shown=" .. tostring(g("_shown")), "c=" .. fmt(g("_color")),
        "tc=" .. fmt(g("_textColor") or { 1, 1, 1, 1 }), "bc=" .. fmt(bd and g("_backdropColor")), "bb=" .. fmt(bd and g("_backdropBorder")),
        "fs=" .. fmt(g("_fontSize")), "tex=" .. fmt(g("_texture")),
        "atlas=" .. fmt(g("_atlas")), "coord=" .. fmt(g("_texCoord") or { 0, 1, 0, 1 }),
        "vc=" .. fmt(g("_vertex") or { 1, 1, 1, 1 }), "text=" .. fmt(g("_text")), "just=" .. fmt(g("_justify")),
        "clamp=" .. fmt(g("_clampInsets") or { 0, 0, 0, 0 }), "bar=" .. fmt(g("_barTexture")),
        "bd=" .. (bd and (tostring(bd.bgFile) .. "|" .. tostring(bd.edgeFile) .. "|" .. tostring(bd.edgeSize)) or "-"),
    }
    return table.concat(parts, ";")
end

-- Every region under `root` by identity, with its description; the pooled art textures are
-- collected apart.
local function snapshot(roots)
    local regions, art = {}, {}
    local function collect(f)
        local pools = rawget(f, "_art")
        if pools then
            for _, list in pairs(pools) do for _, t in ipairs(list) do art[t] = true end end
        end
        for _, k in ipairs(rawget(f, "_kids") or {}) do collect(k) end
    end
    local function walk(f)
        for _, k in ipairs(rawget(f, "_kids") or {}) do
            if not art[k] then
                regions[k] = describe(k)
                walk(k)
            end
        end
    end
    for _, root in ipairs(roots) do
        collect(root)
        regions[root] = describe(root)
        walk(root)
    end
    return regions, art
end

local function sameSnapshot(before, after, msg)
    local n = 0
    for r, was in pairs(before) do
        n = n + 1
        eq(after[r], was, msg)
    end
    ok(n > 80, msg .. ": compared " .. n .. " regions")
end

local function hiddenArt(art, msg)
    for t in pairs(art) do eq(t:IsShown(), false, msg .. ": a pooled art texture is still shown") end
end

-- Two saved sessions, each with one run.
local function seedHistory(ns)
    for i = 1, 2 do
        local r = { start = mock.clock - i * 86400, played = 3600, startLevel = 20, endLevel = 20, stats = ns.Stats.New(), runs = {} }
        r.stop = r.start + 3600
        r.stats.xp.kill = 1000 * i
        r.runs[1] = { name = "The Deadmines", kind = "dungeon", start = r.start, played = 1800, stats = ns.Stats.New() }
        r.runs[1].stats.xp.kill = 100
        ns.char.sessions[i] = r
    end
end

local SWITCHES = {
    { "default", "classic", "default" }, { "default", "blizzard", "default" }, { "classic", "blizzard", "classic" },
    { "forever", "classic", "forever" }, { "mage", "blizzard", "mage" }, { "blizzard", "classic", "blizzard" },
}

for _, seq in ipairs(SWITCHES) do
    test("switching " .. seq[1] .. " > " .. seq[2] .. " > " .. seq[3] .. " leaves nothing of " .. seq[2] .. " behind", function()
        local ns = boot(function(m)
            m.level = 20; m.atlases = ATLASES
            m.honor = { quantity = 8640, maxQuantity = 25000 }
        end)
        mock.inInstance, mock.instanceType, mock.instanceName, mock.mapID = true, "party", "Zul'Farrak", 209
        FireEvent("PLAYER_ENTERING_WORLD", false, false)
        ns.Session:Current().played = 3600
        mock.xp = 400
        seedHistory(ns)
        local LW, H = ns.LiveWindow, ns.History
        ns.Theme:SetTheme(seq[1])
        H:Toggle()
        for _, compact in ipairs({ false, true }) do
            LW:SetCompact(compact)
            ns.Theme:SetTheme(seq[1])
            LW.frame._over = true; LW:Refresh(); LW.frame._over = nil; LW:Refresh()
            H:Refresh()
            local before = snapshot({ LW.frame, H.frame })
            ns.Theme:SetTheme(seq[2])
            LW:Refresh(); H:Refresh()
            ns.Theme:SetTheme(seq[3])
            LW:Refresh(); H:Refresh()
            local after, art = snapshot({ LW.frame, H.frame })
            sameSnapshot(before, after, seq[1] .. (compact and " compact" or " full"))
            if seq[3] ~= "classic" and seq[3] ~= "blizzard" then hiddenArt(art, seq[3]) end
        end
    end)
end


---------------------------------------------------------------------------
-- 8. The history window
---------------------------------------------------------------------------
local function historyOf(key, entry)
    local ns = boot(function(m) m.atlases = ATLASES end)
    seedHistory(ns)
    if key then ns.Theme:SetTheme(key) end
    ns.History:Toggle()
    if entry then ns.History:Select(entry) end
    return ns, ns.History
end

local function colorIs(fs, hex, msg)
    local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    nearList(fs._textColor, { r, g, b, 1 }, msg)
end

test("the history window's size, title, close and top row per theme", function()
    local ns, H = historyOf()
    local f, B = H.frame, H.bar
    -- The "Showing" line's steppers are part of the line: no theme moves them.
    local function steppers() P(B.older, 1, "TOPLEFT", 654, -3); P(B.newer, 1, "TOPLEFT", 716, -3) end
    eq(f._width, 820); eq(f._height, 520); eq(f._clampInsets, nil)
    P(H.title, 1, "TOPLEFT", 20, -16); eq(H.title._width, 82); eq(H.title._height, 20); eq(H.title:GetText(), "Taco Sesh")
    P(H.close, 1, "TOPRIGHT", -18, -14); eq(H.close._width, 24)
    P(B.character, 1, "TOPLEFT", 106, -15); P(B.export, 1, "TOPLEFT", 716, -16) -- after the title, up to the close button
    P(H.content, 1, "TOPLEFT", 0, 0); P(H.content, 2, "BOTTOMRIGHT", 0, 0)
    steppers()

    ns.Theme:SetTheme("classic")
    eq(f._width, 820); eq(f._height, 520); nearList(f._clampInsets, { 0, 0, 25, 0 })
    pointIs(H.title, 1, "CENTER", f, "TOP", 0, 8); eq(H.title._fontSize, 14); eq(H.title._justify, "CENTER"); eq(H.title._width, 200)
    eq(H.title:GetText(), "Taco Sesh History")
    P(H.close, 1, "TOPRIGHT", -12, -12); eq(H.close._width, 20); eq(H.close._height, 20)
    P(B.character, 1, "TOPLEFT", 20, -15); P(B.export, 1, "TOPLEFT", 710, -16) -- the title is on its plate
    P(H.content, 1, "TOPLEFT", 0, 0)
    steppers()

    ns.Theme:SetTheme("blizzard")
    eq(f._width, 820); eq(f._height, 532); nearList(f._clampInsets, { 0, 0, 0, 0 })
    pointIs(H.title, 1, "CENTER", f, "TOP", 0, -14.5); eq(H.title._fontSize, 13)
    P(H.close, 1, "TOPRIGHT", -8, -3.5); eq(H.close._width, 22)
    P(B.character, 1, "TOPLEFT", 20, -15); P(H.top, 1, "TOPLEFT", 0, -12) -- the top row moves down as a whole
    P(H.content, 1, "TOPLEFT", 0, -12); P(H.content, 2, "BOTTOMRIGHT", 0, 0)
    P(H.empty, 1, "TOPLEFT", 0, -12)
    steppers()

    ns.Theme:SetTheme("default")
    eq(f._height, 520); eq(H.title._justify, "LEFT"); eq(H.title._fontSize, 10, "the size it was made with"); eq(H.title:GetText(), "Taco Sesh")
    P(H.title, 1, "TOPLEFT", 20, -16); eq(H.title._width, 82)
    P(H.close, 1, "TOPRIGHT", -18, -14); eq(H.close._width, 24)
    P(B.character, 1, "TOPLEFT", 106, -15); P(H.top, 1, "TOPLEFT", 0, 0)
    P(H.content, 1, "TOPLEFT", 0, 0)
    steppers()
end)

test("the history window is drawn in art with the plain board stepping aside, and the chart panel too", function()
    local ns, H = historyOf("classic")
    local f = H.frame
    local window = rawget(f, "_art").window
    eq(window[1]:IsShown(), true)
    nearList(window[1]._color, { 0.03, 0.03, 0.05, 0.7 })
    pointIs(window[1], 1, "TOPLEFT", f, "TOPLEFT", 8, -8)
    eq(f._backdrop.edgeSize, 32); eq(f._backdrop.insets.left, 8)
    eq(#H.boardPlain, 3)
    for _, t in ipairs(H.boardPlain) do eq(t._alpha, 0) end
    local chart = rawget(H.body, "_art").chart
    eq(#chart, 1 + 8)
    pointIs(chart[1], 1, "TOPLEFT", H.chartPanel, "TOPLEFT", 3, -3)
    eq(H.chartPanel._width, 796); eq(H.chartPanel._height, 176)
    P(H.chartPanel, 1, "TOPLEFT", 12, -119)
    ns.Theme:SetTheme("blizzard")
    for _, t in ipairs(H.boardPlain) do eq(t._alpha, 0) end
    eq(f._backdrop, nil)
    chart = rawget(H.body, "_art").chart
    local shown = 0
    for _, t in ipairs(chart) do if t:IsShown() then shown = shown + 1 end end
    eq(shown, 10, "the fill and a 9-slice")
    ns.Theme:SetTheme("forever")
    for _, t in ipairs(chart) do eq(t:IsShown(), false) end
    for _, t in ipairs(H.boardPlain) do eq(t._alpha, 1) end
    eq(f._backdrop, nil)
end)

test("the tabs draw their faces by state, and their contents move by the art's shift", function()
    local ns, H = historyOf("classic")
    local active = H.q.tab
    for tab, b in pairs(H.tabs) do
        eq(rawget(b, "_art").face.path, "controls.artTab", tab)
        eq(rawget(b.active, "_art").face.path, "controls.artTabActive", tab)
        eq(b.active:IsShown(), tab == active, tab)
        eq(b.plain[1]._alpha, 0); eq(b.active.plain[1]._alpha, 0)
        eq(#rawget(b, "_art").face, 3)
        pointIs(b.over, 1, "TOPLEFT", b, "TOPLEFT", 2, -1); pointIs(b.over, 2, "BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -1)
    end
    local other = H.tabs[active == "gold" and "xp" or "gold"]
    pointIs(rawget(other, "_art").face[1], 1, "TOPLEFT", other, "TOPLEFT", -3, 5)
    pointIs(rawget(other.active, "_art").face[1], 1, "TOPLEFT", other.active, "TOPLEFT", -3, 9)
    H:SetTab("loot")
    eq(H.tabs.loot.active:IsShown(), true); eq(H.tabs[active].active:IsShown(), false)
    ns.Theme:SetTheme("blizzard")
    pointIs(rawget(other, "_art").face[1], 1, "TOPLEFT", other, "TOPLEFT", -3, 7)
    eq(#rawget(other, "_art").face, 3)
    ns.Theme:SetTheme("default")
    for _, b in pairs(H.tabs) do
        eq(b.plain[1]._alpha, 1); eq(b.active.plain[1]._alpha, 1)
        for _, t in ipairs(rawget(b, "_art").face) do eq(t:IsShown(), false) end
        eq(#b.over._points, 0, "no shift left")
    end
end)

test("the buttons: share, export, delete on and off, older and newer, the dropdowns and the segments", function()
    local ns, H = historyOf("classic", 2)
    eq(H.selected.current, false)
    local d = H.deleteButton
    eq(rawget(H.shareButton, "_art").face.path, "controls.artButton"); colorIs(H.shareButton.label, "ffd100")
    eq(rawget(H.bar.export, "_art").face.path, "controls.artButton"); colorIs(H.bar.export.label, "ffd100")
    eq(rawget(d, "_art").face.path, "controls.artButton"); eq(d._alpha, 1); colorIs(d.label, "ffd100")
    eq(d.label._points[1][1], "CENTER"); eq(d.label._justify, "CENTER")
    d:GetScript("OnEnter")(d); d:GetScript("OnLeave")(d)
    colorIs(d.label, "ffd100", "hovering doesn't recolor the art's label")
    -- The session being played can't be deleted: the other face, at full alpha.
    H:Select(1)
    eq(rawget(d, "_art").face.path, "controls.artButtonOff"); eq(d._alpha, 1, "alpha stays")
    colorIs(d.label, "8a8a8a"); eq(d:IsEnabled(), false)
    -- Older and newer, and the dropdowns, with the triangle among the plain.
    eq(rawget(H.bar.older, "_art").face.path, "controls.artStepLeft")
    eq(rawget(H.bar.newer, "_art").face.path, "controls.artStepRight")
    eq(#H.bar.older.plain, 3); eq(H.bar.older.plain[3]._alpha, 0)
    colorIs(H.bar.older.label, "ffd100")
    for _, b in ipairs({ H.bar.character, H.bar.range, H.bar.what }) do
        eq(rawget(b, "_art").face.path, "controls.artDropdown"); eq(#b.plain, 3); eq(b.plain[3]._alpha, 0)
    end
    -- Segments by state.
    local mode = H.chart.mode
    eq(H.q.perHour, true)
    eq(rawget(mode.hour, "_art").face.path, "controls.artSegmentActive"); colorIs(mode.hour.label, "ffd100")
    eq(rawget(mode.total, "_art").face.path, "controls.artSegment"); colorIs(mode.total.label, "9a9a9a")
    eq(#mode.hour.plain, 3)
    H:SetPerHour(false)
    eq(rawget(mode.hour, "_art").face.path, "controls.artSegment"); colorIs(mode.hour.label, "9a9a9a")
    eq(rawget(mode.total, "_art").face.path, "controls.artSegmentActive"); colorIs(mode.total.label, "ffd100")

    -- Blizzard's own labels.
    ns.Theme:SetTheme("blizzard")
    colorIs(H.shareButton.label, "ffd100"); colorIs(H.bar.older.label, "ffffff"); colorIs(mode.total.label, "ffffff")
    colorIs(mode.hour.label, "a9a9a9")
    colorIs(d.label, "8a8a8a")
    eq(rawget(d, "_art").face.path, "controls.artButtonOff")
    eq(#rawget(d, "_art").face, 3, "the red button is three pieces")

    -- Default: the plain buttons, their own colors and places.
    ns.Theme:SetTheme("default")
    eq(H.shareButton.plain[1]._alpha, 1); eq(d.label._points[1][1], "LEFT"); eq(d.label._justify, "LEFT")
    eq(d._alpha, 0.45, "the plain delete button dims")
    for _, t in ipairs(rawget(d, "_art").face) do eq(t:IsShown(), false) end
    colorIs(d.label, "9db3a7"); colorIs(mode.hour.label, "9db3a7"); colorIs(mode.total.label, "ffffff")
    eq(H.bar.older.plain[3]._alpha, 1)
    local c = H.shareButton.label._textColor
    ok(c == nil or c[1] ~= 1 or c[2] ~= 0xd1 / 255, "the share label's own color is back")
    ns.Theme:SetTheme("classic")
    H:Select(1); H:Select(2)
    eq(d._alpha, 1)
    -- The plain hover color is back for the plain button.
    ns.Theme:SetTheme("default")
    H:Select(2)
    d:GetScript("OnEnter")(d); colorIs(d.label, "ff9a8a"); d:GetScript("OnLeave")(d); colorIs(d.label, "9db3a7")
end)

test("the faction dropdown of the chart is drawn in art too", function()
    local ns, H = historyOf("classic", 2)
    H.selected.record.stats.rep[AD] = { name = "Argent Dawn", net = 300 }
    H:SetTab("rep")
    local drop = H.chart.faction
    eq(drop:IsShown(), true)
    eq(rawget(drop, "_art").face.path, "controls.artDropdown"); eq(#drop.plain, 3)
    ns.Theme:SetTheme("default")
    eq(drop.plain[1]._alpha, 1)
end)

test("reused detail rows drop their card and rule art when they turn into another kind of row", function()
    local ns, H = historyOf("classic", 2)
    local rows = H.runs.rows
    eq(rawget(rows[1], "_art").rule.path, "card.artRule"); eq(rows[1].rule:GetAlpha(), 0)
    eq(rawget(rows[2], "_art").card.path, "card.artRun"); eq(rows[2].bg:GetAlpha(), 0)
    ok(#rawget(rows[2], "_art").card > 0 and rawget(rows[2], "_art").card[1]:IsShown())
    pointIs(rawget(rows[2], "_art").card[1], 1, "TOPLEFT", rows[2].bg, "TOPLEFT", 2, -2)
    -- Select the run: its card is the active one.
    H:Select(3)
    local active
    for _, row in ipairs(rows) do if row:IsShown() and row.item and row.item.on then active = row end end
    ok(active, "an active card")
    eq(rawget(active, "_art").card.path, "card.artRunActive")
    -- The runs go away: the same rows are a heading and a note now.
    ns.char.sessions[1].runs = {}
    H:Refresh(); H:Select(2)
    eq(rawget(rows[1], "_art").rule.path, "card.artRule")
    eq(rawget(rows[2], "_art").card.path, nil); eq(rows[2].bg:GetAlpha(), 1)
    for _, t in ipairs(rawget(rows[2], "_art").card) do eq(t:IsShown(), false) end
    eq(rawget(rows[2], "_art").rule.path, nil); eq(rows[2].rule:GetAlpha(), 1)
    -- The breakdown: a rule for headings only.
    local seen = 0
    for _, row in ipairs(H.breakdown.rows) do
        if row:IsShown() and row.item then
            seen = seen + 1
            local path = rawget(row, "_art").rule.path
            eq(path, row.item.head and "card.artRule" or nil)
            eq(row.rule:GetAlpha(), row.item.head and 0 or 1)
        end
    end
    ok(seen > 2, "breakdown rows")
    for _, key in ipairs({ "blizzard", "forever" }) do
        ns.Theme:SetTheme(key)
        for _, row in ipairs(H.breakdown.rows) do
            if row:IsShown() and row.item then
                eq(rawget(row, "_art").rule.path, row.item.head and "card.artRule" or nil)
                eq(row.rule:GetAlpha(), (row.item.head and key == "blizzard") and 0 or 1)
            end
        end
    end
end)

test("bars of the chart are drawn in the status bar texture, turned, and plain again after", function()
    local ns, H = historyOf("classic")
    local function firstPart()
        for _, bar in ipairs(H.chart.bars) do
            for _, part in ipairs(bar.parts) do
                if part:IsShown() and part._height and part._height > 0 then return part end
            end
        end
    end
    local part = firstPart()
    ok(part, "a drawn bar part")
    eq(part._texture, "Interface\\TargetingFrame\\UI-StatusBar")
    nearList(part._texCoord, { 0, 1, 1, 1, 0, 0, 1, 0 })
    ok(part._vertex[1] < 1 or part._vertex[2] < 1, "tinted by the part's color")
    ns.Theme:SetTheme("default")
    nearList(part._vertex, { 1, 1, 1, 1 }); nearList(part._texCoord, { 0, 1, 0, 1 })
    ok(part._color and part._texture == nil, "a color texture again")
    -- A texture that was never a file is never touched.
    local _, H2 = historyOf()
    local plain = nil
    for _, bar in ipairs(H2.chart.bars) do
        for _, p in ipairs(bar.parts) do if p:IsShown() then plain = p end end
    end
    ok(plain, "a plain part")
    eq(plain._vertex, nil); eq(plain._texCoord, nil)
end)

---------------------------------------------------------------------------
-- 9. Redrawing changes nothing
---------------------------------------------------------------------------
local function artSets(files)
    local isArt, n = {}, 0
    for _, f in ipairs(files) do isArt[f] = true end
    isArt["Interface\\TargetingFrame\\UI-StatusBar"] = nil
    for _, f in ipairs(mock.textures) do if isArt[f] or tostring(f):find("^Interface\\Atlas\\") then n = n + 1 end end
    return n
end

for _, key in ipairs({ "classic", "blizzard" }) do
    test("a second refresh of " .. key .. " with nothing changed sets no art texture again", function()
        local ns, H = historyOf(key)
        ns.LiveWindow:Refresh()
        local files = key == "classic" and CLASSIC_FILES or BLIZZARD_FILES
        local first = artSets(files)
        ok(first > 20, "art was drawn: " .. first)
        H:Refresh(); ns.LiveWindow:Refresh()
        eq(artSets(files), first, "Refresh")
        Tick(3)
        eq(artSets(files), first, "the tickers")
        H:SetTab("loot"); H:SetTab("loot")
        ns.LiveWindow:SetCompact(true); ns.LiveWindow:SetCompact(false)
        local after = artSets(files)
        H:Refresh(); ns.LiveWindow:Refresh()
        eq(artSets(files), after, "after switching tabs and views")
    end)
end

---------------------------------------------------------------------------
-- 10. Bad art values never error
---------------------------------------------------------------------------
local function deepCopy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and deepCopy(v) or v end
    return out
end

-- Every table under `t` that has a string key `name`.
local function holders(t, name, found)
    found = found or {}
    if type(t[name]) ~= "nil" then found[#found + 1] = t end
    for _, v in pairs(t) do if type(v) == "table" then holders(v, name, found) end end
    return found
end

local function keyNames(t, names)
    names = names or {}
    for k, v in pairs(t) do
        if type(k) == "string" then names[k] = true end
        if type(v) == "table" then keyNames(v, names) end
    end
    return names
end

local JUNK = { "x", {}, true, -1, 0 }

for _, key in ipairs({ "classic", "blizzard" }) do
    test("malformed " .. key .. " art, field by field, never errors on a switch and a refresh of both windows", function()
        local ns = boot(function(m) m.atlases = ATLASES; m.level = 20; m.honor = { quantity = 100, maxQuantity = 25000 } end)
        seedHistory(ns)
        local LW, H = ns.LiveWindow, ns.History
        H:Toggle()
        local saved = deepCopy(ns.Themes[key])
        local names = {}
        for _, path in ipairs(ART_PATHS) do
            local art = ns.Themes[key]
            for part in path:gmatch("[^%.]+") do art = art[part] end
            for k in pairs(keyNames(art)) do names[k] = true end
        end
        for k in pairs(keyNames(ns.Themes[key].controls.compactArt)) do names[k] = true end
        names.compactArt = true
        for _, path in ipairs(ART_PATHS) do names[path:match("%a+$")] = true end
        local failures, runs = {}, 0
        local function attempt(label)
            runs = runs + 1
            local done, err = pcall(function()
                ns.Theme:SetTheme(key)
                LW:Refresh(); H:Refresh()
                LW:SetCompact(true); LW:SetCompact(false)
                H:SetTab("gold"); H:SetTab("xp")
                ns.Theme:SetTheme("default"); LW:Refresh(); H:Refresh()
            end)
            if not done then failures[#failures + 1] = label .. ": " .. tostring(err):sub(1, 200) end
            TacoSeshThemes[key] = deepCopy(saved)
        end
        local ordered = {}
        for k in pairs(names) do ordered[#ordered + 1] = k end
        table.sort(ordered)
        for _, k in ipairs(ordered) do
            for j, junk in ipairs(JUNK) do
                for _, holder in ipairs(holders(TacoSeshThemes[key], k)) do holder[k] = type(junk) == "table" and {} or junk end
                attempt(k .. " = junk " .. j)
            end
        end
        -- The parts themselves: a list of junk, and junk among good parts.
        for _, path in ipairs(ART_PATHS) do
            for j, junk in ipairs(JUNK) do
                local art = TacoSeshThemes[key]
                for part in path:gmatch("[^%.]+") do art = art[part] end
                art.parts[#art.parts + 1] = type(junk) == "table" and {} or junk
                attempt(path .. " + junk part " .. j)
                art = TacoSeshThemes[key]
                for part in path:gmatch("[^%.]+") do art = art[part] end
                art.parts = { type(junk) == "table" and {} or junk }
                attempt(path .. " only junk part " .. j)
            end
        end
        ok(runs > 100, "ran " .. runs)
        eq(#failures, 0, table.concat(failures, "\n"))
    end)
end

test("switching to art hides the plain band after its gradient is set again", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    local band = ns.LiveWindow.topBand
    -- In the game a gradient writes the texture's alpha too.
    local set = band.SetGradient
    band.SetGradient = function(self, ...) set(self, ...); self._alpha = 0.45 end
    for _ = 1, 3 do
        ns.Theme:SetTheme("default"); ns.Theme:SetTheme("blizzard")
        eq(band._alpha, 0)
    end
end)

test("a title size of zero falls back to the plain size and never reaches the client", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    seedHistory(ns)
    local LW, H = ns.LiveWindow, ns.History
    H:Toggle()
    for _, fs in ipairs({ LW.lines.header, H.title }) do
        local set = fs.SetFont
        fs.SetFont = function(self, file, size, flags) ok(size > 0, "font size " .. tostring(size)); return set(self, file, size, flags) end
    end
    local frame = ns.Themes.classic.frame
    local live, history = frame.liveArt.title.size, frame.historyArt.title.size
    frame.liveArt.title.size, frame.historyArt.title.size = 0, -3
    ns.Theme:SetTheme("classic"); LW:Refresh(); H:Refresh()
    eq(LW.headerSize, LW.headerBase); eq(H.titleSize, H.titleBase)
    ns.Theme:SetTheme("default")
    frame.liveArt.title.size, frame.historyArt.title.size = live, history
end)

test("a backdrop the client can't take makes the art unusable", function()
    local ns = boot()
    for _, bd in ipairs({ { edgeFile = 5 }, { bgFile = {} }, { edgeFile = "E", edgeSize = "x" }, { edgeSize = 0 },
        { tileSize = "x" }, { insets = 3 }, { insets = { left = 1 } } }) do
        sampleTheme(ns, { parts = { { color = "ffffff" } }, backdrop = bd })
        eq(ns.Theme:ArtSpec("frame.sample"), nil)
    end
    sampleTheme(ns, { parts = { { color = "ffffff" } }, backdrop = { bgFile = "B", edgeFile = "E", edgeSize = 8 } })
    ok(ns.Theme:ArtSpec("frame.sample"))
    TacoSeshThemes.test = nil
end)

test("Blizzard with no atlases known draws plain chart bars", function()
    local ns, H = historyOf("blizzard")
    local function look()
        local alphas = {}
        for _, bar in ipairs(H.chart.bars) do
            if bar:IsShown() then
                alphas[#alphas + 1] = bar.alpha
                for _, part in ipairs(bar.parts) do
                    if part:IsShown() then eq(part._texture ~= nil, mock.atlases ~= nil, "textured") end
                end
            end
        end
        table.sort(alphas)
        return table.concat(alphas, " ")
    end
    ok(look():find("0.92"), "more solid with art")
    mock.atlases = nil
    ns.Theme:SetTheme("blizzard")
    ok(look():find("0.72"), "as before without"); ok(not look():find("0.92"))
end)

test("a redraw asks the client for no atlas again, and keeps the button on screen", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    seedHistory(ns)
    ns.Theme:SetTheme("blizzard"); ns.History:Toggle()
    local LW = ns.LiveWindow
    LW:Refresh(); ns.History:Refresh()
    local asked, hides = 0, 0
    local get, set = _G.C_Texture.GetAtlasInfo, LW.compactButton.SetShown
    _G.C_Texture.GetAtlasInfo = function(...) asked = asked + 1; return get(...) end
    LW.compactButton.SetShown = function(self, on) if not on then hides = hides + 1 end; return set(self, on) end
    for _ = 1, 5 do LW:Refresh(); ns.History:Refresh() end
    eq(asked, 0); eq(hides, 0)
end)

test("a segment whose label is not a color keeps the theme's own label colors", function()
    local ns, H = historyOf("classic")
    local controls = ns.Themes.classic.controls
    local on, off = controls.artSegmentActive.label, controls.artSegment.label
    controls.artSegmentActive.label, controls.artSegment.label = true, true
    ns.Theme:SetTheme("classic"); H:Refresh()
    local colors = {}
    for _, b in pairs(H.chart.mode) do colors[#colors + 1] = table.concat(b.label._textColor, ",") end
    controls.artSegmentActive.label, controls.artSegment.label = on, off
    ok(#colors >= 2, "segments"); ok(colors[1] ~= colors[2], "active and not look different")
end)

test("the title plate can be dragged, and the tooltip above the window clears it", function()
    local ns = boot(function(m) m.atlases = ATLASES end)
    local LW, H = ns.LiveWindow, ns.History
    H:Toggle()
    ns.Theme:SetTheme("classic")
    nearList(LW.frame._hitInsets, { 0, 0, -11, 0 }); nearList(H.frame._hitInsets, { 0, 0, -25, 0 })
    LW.frame._bottom = 1
    local T = ns.LiveTooltip
    local function gap()
        local owner = LW.frame
        local tip = { owner = owner, height = 100, frame = CreateFrame("Frame") }
        T.Anchor(tip)
        eq(tip.frame._points[1][1], "BOTTOM")
        return tip.frame._points[1][5]
    end
    local plated = gap()
    ns.Theme:SetTheme("default")
    eq(plated - gap(), 11)
    nearList(LW.frame._hitInsets, { 0, 0, 0, 0 }); nearList(H.frame._hitInsets, { 0, 0, 0, 0 })
end)

---------------------------------------------------------------------------
--- The Delete session button: centered in a drawn face, a text link without one
---------------------------------------------------------------------------
-- The game can keep drawing a text with the alignment it was set with, so in a face the label must be
-- no wider than its text: then only where it is anchored decides where it shows.
local function deleteLabel(H, faced, what)
    local label = H.deleteButton.label
    local point = label._points[1][1]
    eq(point, faced and "CENTER" or "LEFT", what .. ": anchor")
    eq(label:GetJustifyH(), point, what .. ": alignment")
    local slack = label._width - label:GetStringWidth()
    ok(slack >= 0 and slack <= 3, what .. ": the label is " .. slack .. " wider than its text")
    ok(label._width <= H.deleteButton._width, what .. ": the label leaves the button")
end

for _, theme in ipairs({ "classic", "blizzard" }) do
    test(theme .. " centers Delete session in its face, greyed or not, through theme changes", function()
        local ns = boot(function(m) m.atlases = ATLASES end)
        ns.char.sessions[1] = { start = mock.clock - 86400, stop = mock.clock - 82800, played = 3600, startLevel = 20,
            endLevel = 20, stats = ns.Stats.New(), runs = {} }
        local H = ns.History
        H:Toggle()
        for _, key in ipairs({ theme, "default", theme }) do
            ns.Theme:SetTheme(key)
            H:Select(2); eq(H.deleteButton:IsEnabled(), true)
            deleteLabel(H, key == theme, key .. " enabled")
            H:Select(1); eq(H.deleteButton:IsEnabled(), false)
            deleteLabel(H, key == theme, key .. " greyed")
        end
    end)
end
