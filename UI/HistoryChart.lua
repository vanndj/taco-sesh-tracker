-- Taco Sesh Tracker: the bar chart of the history window, with the line of controls above it and
-- the day labels and scroll track below. It draws what History:Refresh hands it.
local _, ns = ...
local C = {}
ns.HistoryChart = C

local D, W, Theme = ns.HistoryData, ns.Widgets, ns.Theme

local LEFT, WIDTH = 20, 728      -- the bars; the "usual" label sits to their right
local TOP, HEIGHT = 121, 131     -- the plot, label room included
local TALLEST, GAP = 112, 4      -- the tallest bar, and the space between bars
local RIGHT = 800
local SMALL = "small"
local DASH = 4
local WHEEL = 4 -- bars per notch
local STRIP = 28 -- what the filter strip (HistoryBar) takes from the plot while it is open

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
        buttons[c.key] = b
        x = x + 1 -- neighbours share a border
    end
    return buttons, x - 1
end

local function setActive(buttons, key)
    for k, b in pairs(buttons) do
        local on = k == key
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

    W.Tooltip(bar, function(self) return D.BarLines(self.entry, C.q) end, function(self, isOver)
        self.stack:SetAlpha(isOver and 1 or self.alpha)
    end)
    W.PassDrag(bar)
    bar:SetScript("OnClick", function(self) ns.History:SelectEntry(self.entry) end)
    bar:Hide()
    return bar
end

local function makeHeader(self, content)
    local f = CreateFrame("Frame", nil, content) -- moves down for the filter strip
    W.Place(f, 0, 0, RIGHT, 1)
    self.head = f
    self.heading = W.Text(f, "body")
    self.note = W.Text(f, "body", "text.muted")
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

    local drop = W.Button(f, 180, 22, "", "controls.dropdownFill", "controls.dropdownBorder")
    drop.label:SetJustifyH("LEFT")
    drop.label:ClearAllPoints()
    drop.label:SetPoint("LEFT", 8, 0)
    drop.triangle = W.Triangle(drop, "down", 4)
    drop.triangle:SetPoint("RIGHT", -8, 0)
    W.Tooltip(drop, function(self) return W.IsCut(self.label) and { self.label:GetText() } or nil end)
    drop:SetScript("OnClick", function(b)
        local items = {}
        for i, faction in ipairs(C.factions or {}) do
            local on = faction.id == C.q.faction
            items[i] = { text = on and (Theme:Code("text.menuActive") .. faction.name .. "|r") or faction.name, on = on,
                func = function() ns.History:SetFaction(faction.id) end }
        end
        W.Menu(b, items, "TacoSeshHistoryMenu")
    end)
    self.faction = drop

    local x
    self.mode, x = segments(f, RIGHT, 98, { { key = "hour", text = "Per hour", width = 66 }, { key = "total", text = "Total", width = 48 } },
        function(key) ns.History:SetPerHour(key == "hour") end)
    self.scope, x = segments(f, x - 6, 98, { { key = "sessions", text = "Sessions", width = 66 }, { key = "runs", text = "Runs", width = 48 } },
        function(key) ns.History:SetScope(key) end)
    x = x - 6 - 54
    self.export = W.Place(W.Action(f, 54, 20, "Export", function() ns.ExportBox:Open() end), x, 98)
    W.Tooltip(self.export, function() return { "Export", "Copy what the history shows, as a table for a spreadsheet or as text." } end)
    self.filter, self.filterLeft = segments(f, x - 6, 98, { { key = "open", text = "Filter", width = 54 } }, function() ns.History:OpenFilter() end)
    W.Tooltip(self.filter.open, function() return { "Filter", "Pick the days, a type of run or a place, and see the totals." } end)
    self.headRight = x
    W.Tooltip(self.scope.runs, function() return C.q.session and { "Show all your runs" } or nil end)
end

local function makeUsual(self, plot)
    -- The dashed line, above the bars but out of the mouse's way.
    local line = CreateFrame("Frame", nil, plot)
    line:SetSize(WIDTH, 1)
    line:SetFrameLevel((plot:GetFrameLevel() or 1) + 8)
    for i = 0, math.floor(WIDTH / DASH / 2) - 1 do
        W.Place(W.Solid(line, "OVERLAY", "bars.usualLine"), i * DASH * 2, 0, DASH, 1)
    end
    self.line = line
    local usual = CreateFrame("Button", nil, plot)
    usual:SetSize(52, 26)
    -- Two texts: word wrap is off, so a second line in one of them would not show.
    usual.label, usual.value = W.Text(usual, SMALL, "text.label"), W.Text(usual, SMALL, "text.label")
    W.Place(usual.label, 0, 0, 52, 13)
    W.Place(usual.value, 0, 13, 52, 13)
    usual.label:SetText("usual")
    W.Tooltip(usual, function() return D.UsualLines(C.focus, C.q, C.peers) end)
    self.usual = usual
end

local function makeTrack(self, f)
    local track = CreateFrame("Frame", nil, f)
    W.Place(track, LEFT, 274, WIDTH, 16)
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
    self.older, self.newer = arrow("left", 0, 8, "Older"), arrow("right", WIDTH - 16, -8, "Newer")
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
    self.clear = segments(plot, WIDTH / 2 + 42, 76, { { key = "clear", text = "Clear filter", width = 84 } }, function() ns.History:ClearFilter() end)
    makeTrack(self, f)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- Makes room for the filter strip, or takes it back.
local function layout(self, open)
    if self.open == open then return end
    self.open = open
    local shift = open and STRIP or 0
    self.height, self.tallest = HEIGHT - shift, TALLEST - shift
    W.Place(self.head, 0, shift, RIGHT, 1)
    W.Place(self.plot, LEFT, TOP + shift, WIDTH, self.height)
end

local function drawHeader(self, total, earned)
    local q = self.q
    local x = LEFT + W.Fit(self.heading, q.session and "This session's runs" or (self.all and "All characters' " or "Your ") .. (q.scope == "runs" and "runs" or "sessions"), 150) + 6
    W.Place(self.heading, LEFT, 101)
    local right = self.open and self.headRight or self.filterLeft
    local parts = D.Parts(nil, q.tab)
    local note = D.EarnedNote(q, total, earned)
    self.note:SetShown(note ~= nil)
    if note then
        W.Place(self.note, x, 101)
        x = x + W.Fit(self.note, note, math.max(40, math.min(180, right - x - (#parts > 1 and 170 or 8)))) + 8
    end
    self.faction:SetShown(q.tab == "rep" and #self.factions > 0)
    if self.faction:IsShown() then
        local name = ""
        for _, faction in ipairs(self.factions) do if faction.id == q.faction then name = faction.name end end
        local width = W.Fit(self.faction.label, name, math.max(40, math.min(170, right - x - 36)))
        W.Place(self.faction, x, 97, width + 30, 22)
        W.Face(self.faction, "controls.artDropdown", { self.faction.triangle })
    end
    for i, key in ipairs(self.legend) do
        local part = #parts > 1 and parts[i]
        key:SetShown(part ~= nil and part ~= false)
        if part then
            key.swatch:SetColorTexture(part.color[1], part.color[2], part.color[3])
            W.Place(key, x, 97)
            x = x + 13 + W.Fit(key.label, part.text, 60) + 8
        end
    end
    setActive(self.scope, not q.session and q.scope or nil) -- neither while it is one session's runs
    setActive(self.mode, q.perHour and "hour" or "total")
    self.filter.open:SetShown(not self.open)
    setActive(self.filter, nil)
    W.DrawAction(self.export)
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

    local parts = D.Parts(e.record.stats, q.tab, q.faction)
    local amount = D.Amount(e.record.stats, q.tab, q.faction)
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
        bar.value:SetText(D.Short(q.tab, v))
        Theme:TextColor(bar.value, loss and "semantic.negative" or "text.value")
    end
    if selected then
        self.arrow:ClearAllPoints()
        self.arrow:SetPoint("TOP", bar, "BOTTOM", 0, 0)
        self.arrow:Show()
    end
end

local function drawUsual(self, usual, unit, zero)
    self.line:SetShown(usual ~= nil)
    self.usual:SetShown(usual ~= nil)
    if not usual then return end
    local y = zero + usual * unit
    self.line:ClearAllPoints()
    self.line:SetPoint("BOTTOMLEFT", 0, y)
    self.usual:ClearAllPoints()
    self.usual:SetPoint("BOTTOMLEFT", WIDTH + 6, math.min(self.tallest - 14, math.max(0, y - 12)))
    self.usual.value:SetText(D.Short(self.q.tab, usual))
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
            W.Place(day.tick, x, 259, 1, 13)
            W.Place(day, x + 4, 259, g.count * (self.slot + GAP) - 5, 13)
            day:SetText(g.text)
            first = first + g.count
        end
    end
end

-- d: bars (newest first), total, earned, q, selected, factions, and peers of the selected
-- record when it is of the sort on the chart. `open`: with the filter strip; `all`: every character's;
-- `part`: not one character's whole history; `reason`: why there is nothing to select, with a
-- button to clear the filter if `canClear`.
function C:Draw(d)
    self.q, self.focus, self.peers, self.factions = d.q, d.selected, d.peers, d.factions
    self.all = d.all
    layout(self, d.open == true)
    local bars = d.bars
    drawHeader(self, d.total, d.earned)

    -- Scrolled: keep the same bars in view when one is added at the newest end.
    if self.offset and self.offset > 0 and self.anchor then
        for i, e in ipairs(bars) do
            if e.record == self.anchor then self.offset = i - 1; break end
        end
    end
    if not self.offset then self.offset = D.FirstOffset(bars, d.selected) end
    self.offset = math.max(0, math.min(self.offset, #bars - D.MAX_BARS))
    self.anchor = bars[self.offset + 1] and bars[self.offset + 1].record

    local count = math.min(D.MAX_BARS, #bars)
    local view = {} -- oldest first
    for i = 1, count do view[i] = bars[self.offset + count + 1 - i] end
    self.slot = math.min(count < 8 and 60 or 80, (WIDTH - GAP * (count - 1)) / math.max(1, count))
    local lo, hi = D.Scale(view, d.q)
    local peak = hi >= -lo and hi or lo -- of the bars: the one to label
    -- The scale takes the usual in, so its line shows even when it is beyond every bar.
    local usual = self.peers and count > 0 and D.Usual(self.peers, self.q) or nil
    if usual then lo, hi = math.min(lo, usual), math.max(hi, usual) end
    local unit = hi > lo and self.tallest / (hi - lo) or 0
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
            bar:SetSize(self.slot, self.height)
            local v = D.Value(e, d.q)
            drawBar(self, bar, e, lo, hi, unit, zero, v == peak or v == 0)
        end
        bar:SetShown(e ~= nil)
    end
    drawUsual(self, usual, unit, zero)
    drawDays(self, view)
    self.empty:SetShown(count == 0)
    if count == 0 then self.empty:SetText(d.reason or D.EmptyChart(d.q, d.total, d.earned, d.part)) end
    self.clear.clear:SetShown(d.canClear == true)
    setActive(self.clear, nil)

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
