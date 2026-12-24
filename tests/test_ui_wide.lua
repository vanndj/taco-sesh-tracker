-- The game's default font (Friz Quadrata) is wider than the mock's: the history window with every
-- letter 20% wider, in each font object's size. "Showing" must still be whole there.

local SIZES = { Small = 10, Large = 16 }

-- Boots, and makes every text made from now on a fifth wider. Returns the texts.
local function wide(setup)
    local ns = boot(setup)
    local texts = {}
    local make = ns.Theme.FontString
    ns.Theme.FontString = function(self, parent, layer, key)
        local fs = make(self, parent, layer, key)
        local template = tostring(fs._template)
        fs._fontSize = template:find("Small") and SIZES.Small or template:find("Large") and SIZES.Large or 12
        local width = fs.GetStringWidth
        fs.GetStringWidth = function(f) return width(f) * 1.2 end
        texts[#texts + 1] = fs
        return fs
    end
    ns.char.sessions[1] = { start = mock.clock - 86400, stop = mock.clock - 82800, played = 3600, startLevel = 20,
        endLevel = 20, stats = ns.Stats.New(), runs = {} }
    ns.char.sessions[1].stats.xp.kill = 1000
    ns.History:Toggle()
    return ns, ns.History, texts
end

local function whole(fs, what)
    ok(fs:IsShown(), what .. ": hidden")
    ok(fs:GetStringWidth() <= (fs._width or 0) or (fs._width or 0) == 0,
        what .. ": '" .. tostring(fs:GetText()) .. "' needs " .. fs:GetStringWidth() .. " and has " .. tostring(fs._width))
end

local function showing(H, texts)
    for _, fs in ipairs(texts) do
        if fs._parent == H.bar.line and fs:GetText() == "Showing" then return fs end
    end
end

test("Showing is never cut, and what is shown starts after it and ends before the ways back", function()
    local ns, H, texts = wide()
    local word = assert(showing(H, texts))
    for _, theme in ipairs({ "default", "classic", "blizzard", "default" }) do
        ns.Theme:SetTheme(theme)
        for _, pick in ipairs({ 0, 1, 2 }) do
            if pick > 0 then H:Select(pick) else H:GoRange() end
            local what = theme .. " " .. pick
            whole(word, what)
            local kind = pick == 0 and "range" or "session"
            local part = H.bar.steps[kind]
            local x = part._points[1][2]
            ok(x >= word._points[1][2] + word._width, what .. ": what is shown starts at " .. x .. ", on the word")
            local right = x + part._width
            if part.pick then right = right + part.pick._width - 1 end
            local stop = 780 - 140 -- Older and Newer
            if pick > 0 then stop = H.bar.back.range._points[1][2]
            elseif H.bar.pick:IsShown() then
                ok(H.bar.pick._points[1][2] >= right, what .. ": the pick button is under the name")
                right = H.bar.pick._points[1][2] + H.bar.pick._width
            end
            ok(right <= stop, what .. ": ends at " .. right .. ", past " .. stop)
        end
    end
end)
