-- Taco Sesh Tracker: the bar chart of the history window, with its line of controls above it and
-- the day labels and scroll track below. It draws the subject History:Redraw hands it.
local _, ns = ...
local C = {}
ns.HistoryChart = C

local D, W, Theme = ns.HistoryData, ns.Widgets, ns.Theme

local LEFT, WIDTH = 20, 728      -- the bars; the "usual" label sits to their right
local TOP, HEIGHT = 149, 106     -- the plot, label room included
local TALLEST, GAP = 90, 4       -- the tallest bar, and the space between bars
local RIGHT = 800
local CONTROLS = 124             -- the y of the line of controls
local BOTTOM = TOP + HEIGHT
local SMALL = "small"
local DASH = 4
local WHEEL = 4 -- bars per notch

C.offset = nil -- how many of the newest bars are scrolled past; nil: open around the selection

local function segments(parent, right, y, choices, onPick)
    local buttons = {}
    local x = right
    for i = #choices, 1, -1 do
        local c = choices[i]
        x = x - c.width
        local b = W.Button(parent, c.width, 20, c.text, "controls.segmentFill", "controls.segmentBorder", SMALL)
        W.Place(b, x, y)
        b.active = W.Solid(b, "BORDER", "controls.segmentActive")
        b.active:SetPoint("TOPLEFT", 1, -1)
        b.active:SetPoint("BOTTOMRIGHT", -1, 1)
        b:SetScript("OnClick", function() onPick(c.key) end)
        -- A greyed half still has to say why.
        if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
        buttons[c.key] = b
        x = x + 1 -- neighbours share a border
    end
    return buttons, x - 1
end

-- `off`, if given, is a set of keys that can't be picked.
local function setActive(buttons, key, off)
    for k, b in pairs(buttons) do
        local on = k == key
        local dim = off ~= nil and off[k] == true
        b:SetEnabled(not dim)
        b:SetAlpha(dim and Theme:Number("controls.disabledAlpha", 1) or 1)
        b.active:SetShown(on)
        W.Face(b, on and "controls.artSegmentActive" or "controls.artSegment", { b.active })
        -- The art colors the label itself, if it has a color for it.
        if not b.faced then Theme:TextColor(b.label, on and "controls.segmentTextActive" or "controls.segmentText") end
    end
end

-- The two-way switches look alike elsewhere in the window too.
C.Segments, C.SetActive = segments, setActive

local function makeBar(plot)
    local bar = CreateFrame("Button", nil, plot)
    bar.on = W.Solid(bar, "BACKGROUND", "bars.selected")
    bar.on:SetAllPoints()
    W.Highlight(bar, "bars.hover")
    bar.stack = CreateFrame("Frame", nil, bar)
    bar.stack:SetAllPoints()
    bar.parts = {}
    for i = 1, 3 do bar.parts[i] = bar.stack:CreateTexture(nil, "ARTWORK") end

    local over = CreateFrame("Frame", nil, bar)
    over:SetAllPoints()
    bar.value = W.Text(over, SMALL, nil, "CENTER")
    -- Four steps across the bar look like a slanted break in it.
    bar.broken = CreateFrame("Frame", nil, over)
    bar.breaks = {}
    for i = 1, 4 do bar.breaks[i] = W.Solid(bar.broken, "ARTWORK", "bars.breakMark") end

    W.Tooltip(bar, function(self) return ns.HistorySubject.BarLines(C.sub, self.entry, C.q) end, function(self, isOver)
        self.stack:SetAlpha(isOver and 1 or self.alpha)
    end)
    W.PassDrag(bar)
    bar:SetScript("OnClick", function(self) ns.History:SelectEntry(self.entry) end)
    bar:Hide()
    return bar
end

-- A dropdown in the line of controls. `items()` are for W.Menu.
local function makeDrop(f, tip, items)
    local drop = W.Button(f, 180, 22, "", "controls.dropdownFill", "controls.dropdownBorder")
    drop.label:SetJustifyH("LEFT")
    drop.label:ClearAllPoints()
    drop.label:SetPoint("LEFT", 8, 0)
    drop.triangle = W.Triangle(drop, "down", 4)
    drop.triangle:SetPoint("RIGHT", -8, 0)
    W.Tooltip(drop, tip)
    drop:SetScript("OnClick", function(b) W.Menu(b, items(), "TacoSeshHistoryMenu") end)
    return drop
end

local function placeDrop(drop, x, width)
    W.Place(drop, x, CONTROLS - 1, width, 22)
    W.Face(drop, "controls.artDropdown", { drop.triangle })
end

local function makeHeader(self, f)
    self.heading = W.Text(f, "body")
    self.legend = {}
    for i = 1, 3 do
        local key = CreateFrame("Frame", nil, f)
        key:SetSize(80, 22)
        key.swatch = key:CreateTexture(nil, "ARTWORK")
        key.swatch:SetSize(9, 9)
        key.swatch:SetPoint("LEFT")
        key.label = W.Text(key, SMALL, "text.label")
        key.label:SetPoint("LEFT", 13, 0)
        self.legend[i] = key
    end

    self.faction = makeDrop(f, function(self)
        local name = W.IsCut(self.label) and self.label:GetText()
        return { name or "Faction", "The tab, the chart and the lists follow it." }
    end, function()
        local items = {}
        for i, faction in ipairs(C.factions or {}) do
            local on = faction.id == C.q.faction
            items[i] = { text = on and (Theme:Code("text.menuActive") .. faction.name .. "|r") or faction.name, on = on,
                func = function() ns.History:SetFaction(faction.id) end }
        end
        return items
    end)
    self.gold = makeDrop(f, function()
        return { "What gold is measured by", "Gold earned is money from vendors, quests and loot. Farm value is coin,",
            "quests and what the looted items were worth, sold or not.", "The tab, the chart and the lists follow it." }
    end, function()
        local items = {}
        for i, key in ipairs(ns.HistorySubject.GoldMeasures(C.sub.view, C.q.scope)) do
            items[i] = { text = D.TEXT[key].name, on = key == C.q.gold, func = function() ns.History:SetGold(key) end }
        end
        return items
    end)

    local x
    self.mode, x = segments(f, RIGHT, CONTROLS, { { key = "hour", text = "Per hour", width = 64 }, { key = "total", text = "Total", width = 48 } },
        function(key) ns.History:SetPerHour(key == "hour") end)
    self.scope, x = segments(f, x - 6, CONTROLS, { { key = "sessions", text = "Sessions", width = 64 }, { key = "runs", text = "Runs", width = 48 } },
        function(key) ns.History:SetScope(key) end)
    self.controlsLeft = x
    self.scopeOff = {}
    for key, b in pairs(self.scope) do
        W.Tooltip(b, function()
            local _, tip = ns.History:ScopeInfo(key)
            return tip
        end)
    end
end

-- What the text beside the plot says in full, by what C:Draw found it to be.
local function usualTip()
    local q = C.q
    if C.usualKind == "place" then return { "Each dash is the usual of that run's place", "Hover over a bar for its value." } end
    if C.usualKind == "character" then return { "Each dash is that character's usual", "Hover over a bar for its value." } end
    local e = C.usualEntry
    local owner = e.name and (e.name .. "'s")
    -- A run's place is only named when the value is certainly of that place.
    local place = e.kind == "run" and (C.usualOpen or C.sub.view.filter.place) and " " .. D.PlaceName(e) or ""
    return {
        (owner or "Your") .. " usual" .. place .. ": " .. D.Full(D.Stat(q), C.usualValue) .. (q.perHour and " an hour" or ""),
        "The average of all " .. (owner or "your") .. " " .. (q.scope == "runs" and "runs of that place" or "sessions")
            .. " that " .. D.EarnedText(q) .. ", whatever days you picked." .. (q.perHour and " Longer ones count for more." or ""),
    }
end

-- A dashed line, above the bars but out of the mouse's way.
local function dashedLine(plot, width, count)
    local line = CreateFrame("Frame", nil, plot)
    line:SetSize(width, 1)
    line:SetFrameLevel((plot:GetFrameLevel() or 1) + 8)
    line.dashes = {}
    for i = 1, count do
        line.dashes[i] = W.Solid(line, "OVERLAY", "bars.usualLine")
        W.Place(line.dashes[i], (i - 1) * DASH * 2, 0, DASH, 1)
    end
    return line
end

local function makeUsual(self, plot)
    self.line = dashedLine(plot, WIDTH, math.floor(WIDTH / DASH / 2))
    -- One per bar, for when the usuals differ.
    self.dashes, self.usuals = {}, {}
    for i = 1, D.MAX_BARS do
        self.dashes[i] = dashedLine(plot, 80, math.ceil((80 + GAP) / DASH / 2) + 1)
        self.dashes[i]:Hide()
    end
    local usual = CreateFrame("Button", nil, plot)
    usual:SetSize(54, 26)
    -- A text per line: word wrap is off, so a second line in one of them would not show.
    usual.label, usual.value, usual.third = W.Text(usual, SMALL, "text.label"), W.Text(usual, SMALL, "text.label"), W.Text(usual, SMALL, "text.label")
    W.Place(usual.label, 0, 0, 54, 13)
    W.Place(usual.value, 0, 13, 54, 13)
    W.Place(usual.third, 0, 26, 54, 13)
    W.Tooltip(usual, usualTip)
    self.usual = usual
end

local function makeTrack(self, f)
    local track = CreateFrame("Frame", nil, f)
    W.Place(track, LEFT, BOTTOM + 21, WIDTH, 16)
    local groove = W.Solid(track, "BACKGROUND", "controls.scrollTrack")
    W.Place(groove, 20, 5, WIDTH - 40, 5)
    local grabbed = 0
    track.thumb = W.Thumb(track, function() grabbed = self.offset or 0 end, function(dx)
        local offset = math.max(0, math.min(track.max, math.floor(grabbed - dx * track.max / track.travel + 0.5)))
        if offset ~= self.offset then ns.History:ScrollChart(offset - self.offset) end
    end)
    local function arrow(way, x, step, tip)
        local b = CreateFrame("Button", nil, track)
        W.Place(b, x, 0, 16, 16)
        W.Highlight(b, "controls.highlight")
        W.Triangle(b, way, 5):SetPoint("CENTER")
        W.Tooltip(b, function() return { tip } end)
        b:SetScript("OnClick", function() ns.History:ScrollChart(step) end)
        return b
    end
    self.track = track
    self.older, self.newer = arrow("left", 0, 8, "Scroll to older ones"), arrow("right", WIDTH - 16, -8, "Scroll to newer ones")
end

function C:Create(f)
    makeHeader(self, f)
    local plot = CreateFrame("Frame", nil, f)
    W.Place(plot, LEFT, TOP, WIDTH, HEIGHT)
    plot:EnableMouseWheel(true)
    plot:SetScript("OnMouseWheel", function(_, delta) ns.History:ScrollChart(-delta * WHEEL) end)
    self.plot = plot
    self.bars, self.days = {}, {}
    for i = 1, D.MAX_BARS do
        self.bars[i] = makeBar(plot)
        local day = W.Text(f, SMALL, "text.muted")
        day.tick = W.Solid(f, "ARTWORK", "bars.dayTick")
        self.days[i] = day
    end
    self.base = W.Solid(plot, "ARTWORK", "bars.baseline")
    makeUsual(self, plot)
    self.arrow = W.Triangle(plot, "up", 5, "bars.pointer")
    self.empty = W.Text(plot, "body", "text.muted", "CENTER")
    self.empty:SetPoint("CENTER")
    self.empty:SetWidth(WIDTH)
    makeTrack(self, f)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function drawHeader(self)
    local q = self.q
    local label, tally, brief = ns.HistorySubject.ChartLabel(self.sub, q)
    local parts = D.Parts(nil, D.Stat(q))
    local gold = q.tab == "gold"
    -- The gold tab's line has the most on it. With too little room the heading is cut short, and else the
    -- legend goes: the Breakdown has its colors too.
    if gold then
        local pick, colors = W.Fit(self.gold.label, D.TEXT[q.gold].name, 300) + 30 + 8, 0
        for i, key in ipairs(self.legend) do colors = colors + 13 + W.Fit(key.label, parts[i].text, 200) + 10 end
        local function fits(text, more) return LEFT + W.Fit(self.heading, text, 1000) + 10 + pick + more <= self.controlsLeft end
        if not fits(label, colors) then
            if fits(brief, colors) then
                label = brief
            else
                parts = {}
                if not fits(label, 0) then label = brief end
            end
        end
    end
    local x = LEFT + W.Fit(self.heading, label, gold and 1000 or 230) + 10
    W.Place(self.heading, LEFT, CONTROLS + 3)
    local right = self.controlsLeft - 10
    self.faction:SetShown(q.tab == "rep" and #self.factions > 0)
    if self.faction:IsShown() then
        local name = ""
        for _, faction in ipairs(self.factions) do if faction.id == q.faction then name = faction.name end end
        local width = W.Fit(self.faction.label, name, math.max(40, math.min(170, right - x - 30)))
        placeDrop(self.faction, x, width + 30)
        x = x + width + 38
    end
    self.gold:SetShown(gold)
    if gold then
        local width = W.Fit(self.gold.label, D.TEXT[q.gold].name, 300) + 30
        placeDrop(self.gold, x, width)
        x = x + width + 8
    end
    for i, key in ipairs(self.legend) do
        local part = #parts > 1 and parts[i]
        key:SetShown(part ~= nil and part ~= false)
        if part then
            key.swatch:SetColorTexture(part.color[1], part.color[2], part.color[3])
            W.Place(key, x, CONTROLS - 1)
            x = x + 13 + W.Fit(key.label, part.text, gold and 200 or 60) + 10
        end
    end
    for key in pairs(self.scope) do self.scopeOff[key] = not ns.History:ScopeInfo(key) end
    setActive(self.scope, q.scope, self.scopeOff)
    setActive(self.mode, q.perHour and "hour" or "total")
    return tally
end

-- Draws one bar. `unit` is its height per amount, `zero` the zero line's height in the plot.
local function drawBar(self, bar, e, lo, hi, unit, zero, labelled)
    local q = self.q
    local v = D.Value(e, q)
    local loss, short = v < 0, D.IsShort(e, q)
    local selected = self.focus ~= nil and self.focus.record == e.record
    local clipped = v > hi or v < lo
    local height = math.max(2, (loss and math.min(-v, -lo) or math.min(v, hi)) * unit)
    bar.entry = e
    bar.on:SetShown(selected)
    bar.alpha = Theme:Number("bars.alpha." .. (short and (selected and "shortSelected" or "short") or (selected and "selected" or "normal")), 1)
    -- A theme's chart art may draw the bars in a texture, turned a quarter so its grain runs up the
    -- bar, and set how solid the ones that aren't selected are.
    local art = Theme:ArtSpec("frame.chartArt")
    if art and not short and not selected and type(art.barAlpha) == "number" then
        bar.alpha = math.max(0, math.min(1, art.barAlpha))
    end
    bar.stack:SetAlpha(bar:IsMouseOver() and 1 or bar.alpha)

    local parts = D.Parts(e.record.stats, D.Stat(q), q.faction)
    local amount = D.Amount(e.record.stats, D.Stat(q), q.faction)
    local file = art and art.barTexture
    if type(file) ~= "string" or file == "" then file = nil end
    local y = loss and zero - height or zero
    for i, texture in ipairs(bar.parts) do
        local part = parts[i]
        local h = part and amount ~= 0 and height * part.amount / amount or 0
        texture:SetShown(h > 0)
        if h > 0 then
            local color = loss and Theme:RGB("bars.loss") or part.color
            if file then
                if texture.file ~= file then texture:SetTexture(file) end
                texture:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
                texture:SetVertexColor(color[1], color[2], color[3])
                texture.file = file
            else
                if texture.file then -- it was textured: plain again
                    texture:SetVertexColor(1, 1, 1, 1)
                    texture:SetTexCoord(0, 1, 0, 1)
                    texture.file = nil
                end
                texture:SetColorTexture(color[1], color[2], color[3])
            end
            texture:ClearAllPoints()
            texture:SetPoint("BOTTOMLEFT", 0, y)
            texture:SetPoint("BOTTOMRIGHT", 0, y)
            texture:SetHeight(h)
            y = y + h
        end
    end

    bar.broken:SetShown(clipped)
    if clipped then
        -- Near the far end of the bar: the top, or the bottom of a loss.
        bar.broken:ClearAllPoints()
        bar.broken:SetPoint("BOTTOMLEFT", 0, loss and zero - height + 8 or zero + height - 16)
        bar.broken:SetSize(self.slot, 8)
        for i, step in ipairs(bar.breaks) do W.Place(step, (i - 1) * self.slot / 4, 4 - i, self.slot / 4, 4) end
    end
    bar.value:SetShown(selected or clipped or labelled)
    if bar.value:IsShown() then
        bar.value:ClearAllPoints()
        bar.value:SetPoint("BOTTOM", bar, "BOTTOM", 0, (loss and zero or zero + height) + 3)
        bar.value:SetWidth(self.slot + 24)
        bar.value:SetText(D.Short(D.Stat(q), v))
        Theme:TextColor(bar.value, loss and "semantic.negative" or "text.value")
    end
    if selected then
        self.arrow:ClearAllPoints()
        self.arrow:SetPoint("TOP", bar, "BOTTOM", 0, 0)
        self.arrow:Show()
    end
end

-- A bar's own stretch of dashes, in step with those beside it so that equal ones join up.
local function drawDash(line, x, y, width)
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", x, y)
    line:SetSize(width, 1)
    local start = -(x % (DASH * 2))
    for i, dash in ipairs(line.dashes) do
        local from = start + (i - 1) * DASH * 2
        local a, b = math.max(0, from), math.min(width, from + DASH)
        dash:SetShown(b > a)
        if b > a then W.Place(dash, a, 0, b - a, 1) end
    end
end

-- The dashed lines, and beside the plot what they are worth.
local function drawUsual(self, view, unit, zero)
    local usuals = self.usuals
    local first, firstEntry, open, openEntry
    local same, flat = true, #view > 0
    for i, e in ipairs(view) do
        local u = usuals[i]
        if self.focus and self.focus.record == e.record then open, openEntry = u, e end
        if u == nil then
            same, flat = false, false
        elseif first == nil then
            first, firstEntry = u, e
        elseif u ~= first then
            same, flat = false, false
        end
    end

    self.line:SetShown(flat)
    if flat then
        self.line:ClearAllPoints()
        self.line:SetPoint("BOTTOMLEFT", 0, zero + first * unit)
    end
    for i, line in ipairs(self.dashes) do
        local u = nil
        if not flat then u = usuals[i] end
        line:SetShown(u ~= nil)
        if u then
            drawDash(line, (i - 1) * (self.slot + GAP), zero + u * unit, self.slot + (usuals[i + 1] == u and GAP or 0))
        end
    end

    -- With several usuals in view the value is that of the open one, or none.
    local value, entry
    if openEntry then
        value, entry = open, openEntry
    elseif same then
        value, entry = first, firstEntry
    end
    local q, kind = self.q, nil
    if first ~= nil then
        if value ~= nil then
            kind = "value"
        elseif q.scope == "runs" and not self.sub.view.filter.place then
            kind = "place"
        elseif self.sub.view.all then
            kind = "character"
        end
    end
    local usual = self.usual
    usual:SetShown(kind ~= nil)
    self.usualKind, self.usualValue, self.usualEntry, self.usualOpen = kind, value, entry, openEntry ~= nil
    if not kind then return end
    local lines, top = 3, nil -- `top` is down from the top of the plot
    if kind == "value" then
        lines = 2
        usual.label:SetText(q.scope == "runs" and "usual run" or "usual")
        usual.value:SetText(D.Short(D.Stat(q), value))
        top = HEIGHT - (zero + value * unit) - 14 -- beside its line
    else
        usual.label:SetText("dashes:")
        usual.value:SetText("usual per")
        usual.third:SetText(kind)
        top = HEIGHT / 2 - 13
    end
    usual.third:SetShown(lines == 3)
    usual:SetHeight(13 * lines)
    usual:ClearAllPoints()
    usual:SetPoint("TOPLEFT", WIDTH + 4, -math.max(0, math.min(HEIGHT - 13 * lines, top)))
end

local function drawDays(self, view)
    local groups = D.Days(view)
    local first = 0
    for i, day in ipairs(self.days) do
        local g = groups[i]
        day:SetShown(g ~= nil)
        day.tick:SetShown(g ~= nil)
        if g then
            local x = LEFT + first * (self.slot + GAP)
            W.Place(day.tick, x, BOTTOM + 2, 1, 17)
            W.Place(day, x + 4, BOTTOM + 6, g.count * (self.slot + GAP) - 5, 13)
            day:SetText(g.text)
            first = first + g.count
        end
    end
end

-- d: sub (HistorySubject), q, bars (newest first) and factions.
function C:Draw(d)
    self.sub, self.q, self.factions = d.sub, d.q, d.factions or {}
    self.focus = d.sub.entry
    local bars = d.bars
    local tally = drawHeader(self)

    -- Scrolled: keep the same bars in view when one is added at the newest end.
    if self.offset and self.offset > 0 and self.anchor then
        for i, e in ipairs(bars) do
            if e.record == self.anchor then self.offset = i - 1; break end
        end
    end
    if not self.offset then self.offset = D.FirstOffset(bars, self.focus) end
    self.offset = math.max(0, math.min(self.offset, #bars - D.MAX_BARS))
    self.anchor = bars[self.offset + 1] and bars[self.offset + 1].record

    local count = math.min(D.MAX_BARS, #bars)
    local view = {} -- oldest first
    for i = 1, count do view[i] = bars[self.offset + count + 1 - i] end
    self.slot = math.min(count < 8 and 60 or 80, (WIDTH - GAP * (count - 1)) / math.max(1, count))
    local lo, hi = D.Scale(view, d.q)
    -- The one bar to label beside the open one: the highest of those that set the scale.
    local peak, top = hi >= -lo and hi or lo, nil
    for _, e in ipairs(view) do
        if D.Value(e, d.q) == peak and (not top or D.IsShort(top, d.q)) then top = e end
    end
    -- The scale takes the usuals in, so their dashes show even beyond every bar.
    for i = 1, D.MAX_BARS do
        local u = nil
        if view[i] then u = ns.HistorySubject.UsualOf(d.sub.view, view[i], d.q) end
        self.usuals[i] = u
        if u then lo, hi = math.min(lo, u), math.max(hi, u) end
    end
    local unit = hi > lo and TALLEST / (hi - lo) or 0
    local zero = -lo * unit
    self.zero = zero
    self.base:ClearAllPoints()
    self.base:SetPoint("BOTTOMLEFT", 0, zero - 1)
    self.base:SetSize(WIDTH, 1)
    self.arrow:Hide()
    for i, bar in ipairs(self.bars) do
        local e = view[i]
        if e then
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", (i - 1) * (self.slot + GAP), 0)
            bar:SetSize(self.slot, HEIGHT)
            drawBar(self, bar, e, lo, hi, unit, zero, e == top)
        end
        bar:SetShown(e ~= nil)
    end
    drawUsual(self, view, unit, zero)
    drawDays(self, view)
    self.empty:SetShown(count == 0)
    if count == 0 then self.empty:SetText(D.EmptyChart(d.q, tally.count, tally.earned, true, tally.known)) end

    self.track:SetShown(#bars > D.MAX_BARS)
    if #bars > D.MAX_BARS then
        local room = WIDTH - 40
        local size = math.max(20, room * D.MAX_BARS / #bars)
        self.track.max, self.track.travel = #bars - D.MAX_BARS, math.max(1, room - size)
        W.Place(self.track.thumb, 20 + (room - size) * (1 - self.offset / (#bars - D.MAX_BARS)), 5, size, 5)
        local dim = Theme:Number("controls.dimAlpha", 1)
        self.older:SetAlpha(self.offset < #bars - D.MAX_BARS and 1 or dim)
        self.newer:SetAlpha(self.offset > 0 and 1 or dim)
    end
    self.count = #bars
end

-- Opens the chart around `record` again if its bar is out of view, or around its date if it has none.
function C:Reveal(bars, record)
    for i, e in ipairs(bars) do
        if e.record == record then
            if self.offset and (i <= self.offset or i > self.offset + D.MAX_BARS) then self.offset = nil end
            return
        end
    end
    self.offset = nil
end
