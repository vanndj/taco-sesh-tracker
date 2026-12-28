-- Tiny test harness. Results are collected in __results for tests/run.py.
__results = {}

function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    table.insert(__results, { name = name, ok = ok, err = ok and nil or tostring(err) })
end

function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

function ok(cond, msg)
    if not cond then error(msg or "assertion failed", 2) end
end

local function loadAddon()
    local ns = {}
    for i = 1, #ADDON_FILES do
        local chunk = assert(loadfile(ADDON_FILES[i]))
        chunk("TacoSeshTracker", ns)
    end
    FireEvent("ADDON_LOADED", "TacoSeshTracker")
    return ns
end

-- Fresh mock + addon load. `setup(mock)` runs before the addon loads (e.g. to seed saved data).
-- opts.noLogin skips PLAYER_LOGIN, and opts.noWorld the PLAYER_ENTERING_WORLD after it (to test
-- events that arrive during the loading screen).
function boot(setup, opts)
    ResetMock()
    if setup then setup(mock) end
    local ns = loadAddon()
    if not (opts and opts.noLogin) then
        FireEvent("PLAYER_LOGIN")
        if not (opts and opts.noWorld) then FireEvent("PLAYER_ENTERING_WORLD", true, false) end
    end
    return ns
end

-- Log out, stay logged out for `seconds`, then log back in with the saved data kept.
-- `arrive` runs between PLAYER_LOGIN and PLAYER_ENTERING_WORLD. Zero seconds is a /reload.
-- Returns the freshly loaded namespace.
function relog(seconds, arrive)
    FireEvent("PLAYER_LOGOUT")
    Tick(seconds or 0, true)
    mock.frames, mock.tickers, mock.timers = {}, {}, {}
    _G.JumpOrAscendStart = mock.jumpBase -- a new UI starts without the old hooks
    _G.SlashCmdList = {}
    local ns = loadAddon()
    FireEvent("PLAYER_LOGIN")
    if arrive then arrive(ns) end
    local isReload = (seconds or 0) == 0
    FireEvent("PLAYER_ENTERING_WORLD", not isReload, isReload)
    return ns
end

-- Press the jump key `n` times (default once), `gap` seconds apart (default 0.5).
function Jump(n, gap)
    for i = 1, n or 1 do
        if i > 1 then Tick(gap or 0.5) end
        JumpOrAscendStart()
    end
end

-- Text without icons and colors.
function plain(s)
    return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- The rows on screen in one of the history window's lists (`breakdown` or `runs`), one per line.
function listText(list)
    local lines = {}
    for _, row in ipairs(list.rows) do
        if row:IsVisible() then
            local parts = {}
            for _, name in ipairs({ "label", "share", "value", "rate" }) do
                local t = plain(row[name]:GetText())
                if t ~= "" then parts[#parts + 1] = t end
            end
            lines[#lines + 1] = table.concat(parts, " | ")
        end
    end
    return table.concat(lines, "\n")
end

-- The live window's hover tooltip. Keys of the cards on screen, top to bottom.
function tipCards(ns)
    local tip, keys = ns.LiveTooltip, {}
    if not (tip.frame and tip.frame:IsShown()) then return keys end
    for key, card in pairs(tip.cards) do
        if card.frame:IsShown() then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b) return tip.cards[a].frame._points[1][3] > tip.cards[b].frame._points[1][3] end)
    return keys
end

local function joined(...)
    local parts = {}
    for _, fs in ipairs({ ... }) do
        local t = fs:IsShown() and plain(fs:GetText()) or ""
        if t ~= "" then parts[#parts + 1] = t end
    end
    return table.concat(parts, " | ")
end

-- One card's text, a line per row; "" when the card isn't on screen.
function tipCard(ns, key)
    local card = ns.LiveTooltip.cards and ns.LiveTooltip.cards[key]
    if not (card and card.frame:IsShown()) then return "" end
    local out = {}
    local function add(line) if line ~= "" then out[#out + 1] = line end end
    add(joined(card.name, card.total))
    add(joined(card.rate, card.compare))
    add(joined(card.goalLeft, card.goalRight))
    for _, line in ipairs(card.lines) do add(joined(line.label, line.value, line.rate)) end
    return table.concat(out, "\n")
end

-- Everything written on the tooltip.
function tipText(ns)
    local tip = ns.LiveTooltip
    if not (tip.frame and tip.frame:IsShown()) then return "" end
    local out = { joined(tip.title, tip.played) }
    local session = joined(tip.sessionLine)
    if session ~= "" then out[#out + 1] = session end
    for _, key in ipairs(tipCards(ns)) do out[#out + 1] = tipCard(ns, key) end
    out[#out + 1] = joined(tip.empty)
    out[#out + 1] = joined(tip.hint)
    out[#out + 1] = joined(tip.footer)
    if tip.foldHint and tip.foldHint:IsShown() then out[#out + 1] = joined(tip.foldHint) end
    return table.concat(out, "\n")
end

-- Clicks History's Share button and picks a channel from its menu.
function shareTo(H, channel)
    local items, menuUtil = {}, MenuUtil
    MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, t, fn) items[plain(t)] = fn end, CreateTitle = function() end })
    end }
    H.shareButton:Click()
    MenuUtil = menuUtil
    ok(items[channel], "not in the menu: " .. channel)
    items[channel]()
end
