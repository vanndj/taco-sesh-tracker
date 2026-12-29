-- Taco Sesh Tracker: the three columns under the history chart, about whatever the window shows (a range,
-- a session or a run): its numbers, where they came from, and its places or runs.
local _, ns = ...
local V = {}
ns.HistoryDetails = V

local Format, D, F, S, W, Theme = ns.Format, ns.HistoryData, ns.HistoryFilter, ns.HistorySubject, ns.Widgets, ns.Theme

local LEFT, MIDDLE, RIGHT = 20, 248, 533
local LEFT_WIDTH, COLUMN = 224, 267
local TOP, HEIGHT = 300, 204
local SHORT_HEIGHT = 174 -- the right column of a session or run stops above the buttons under it
local SWITCH_TOP, PAGE_TOP = 298, 324 -- the switch over the middle column, and the list under it
-- Both pairs of the switch: only one of "zones" and "run" shows.
local PAGES = { { key = "breakdown", text = "Breakdown", width = 74 }, { key = "zones", text = "Zones", width = 54 },
    { key = "run", text = "This run", width = 64 } }
local Stat = D.Stat -- what a query is about
local TEXT, SMALL = "body", "small"
local NUMBER, GOLD_NUMBER, COIN = 18, 16, 12 -- sizes of the main number, on the gold tab, and of its coins
local NO_ZONES_ACTIVITY = { "Zones", "Zones are kept for whole sessions.", "Pick Everything to see them." }
local NO_ZONES_STAT = { "Zones", "Only experience and gold are kept by zone." }
local OUTSIDE_TIP = { "Outside the runs", "Questing, travel and town, such as selling",
    "what the runs dropped. With the runs above,", "this makes up the whole session." }

local function linkItem(link)
    if not (IsModifiedClick and IsModifiedClick("CHATLINK")) then return end
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    if insert then insert(link) end
end

---------------------------------------------------------------------------
-- Left: the record
---------------------------------------------------------------------------
local function makeRecord(self, f)
    local r = { lines = {}, parts = {} }
    local host = CreateFrame("Frame", nil, f)
    W.Place(host, LEFT, TOP, LEFT_WIDTH, HEIGHT)
    host:EnableMouse(true) -- for the tooltip
    W.PassDrag(host)
    local function text(font, color, wrap)
        local fs = W.Text(host, font, color)
        if wrap then
            fs:SetWordWrap(true)
            fs:SetJustifyV("TOP")
        end
        r.parts[#r.parts + 1] = fs
        return fs
    end
    r.title = text("title", "text.detailTitle")
    r.title:SetJustifyV("TOP")
    r.first = text(TEXT, "text.muted")
    r.second = text(TEXT, "text.muted")
    r.none = text(TEXT, "text.muted", true)
    r.number = text("large")
    r.unit = text(TEXT, "text.muted")
    r.unit:SetPoint("BOTTOMLEFT", r.number, "BOTTOMRIGHT", 5, 1)
    r.amount = text(TEXT, "text.body")
    r.net = text(SMALL, "text.body") -- small: it is the longest line
    for i = 1, 4 do r.lines[i] = text(TEXT, "text.body", true) end

    local best = CreateFrame("Button", nil, host)
    best:SetSize(214, 20)
    W.Highlight(best, "controls.highlight")
    best.label = W.Text(best, TEXT, "text.label")
    best.arrow = W.Triangle(best, "right", 4)
    W.PassDrag(best)
    W.Tooltip(best, function(b)
        local e = b.entry
        if not e then return nil end
        local lines = { e.kind == "run" and "Open the best run" or "Open the best session", (e.who and e.who .. ", " or "") .. D.Title(e) }
        if W.IsCut(b.label) then lines[#lines + 1] = b.label:GetText() end
        return lines
    end)
    best:SetScript("OnClick", function(b) ns.History:SelectEntry(b.entry) end)
    r.best, r.host = best, host

    -- The full text of whatever was cut off, and what a range's numbers leave out.
    W.Tooltip(host, function()
        local lines = {}
        for _, fs in ipairs(r.parts) do
            if fs == r.first and r.fullFirst then lines[#lines + 1] = r.fullFirst
            elseif fs.noRoom then lines[#lines + 1] = fs:GetText()
            elseif fs:IsShown() and (fs:GetText() or "") ~= "" and W.IsCut(fs) then lines[#lines + 1] = fs:GetText() end
        end
        local sub = V.sub
        if sub and sub.kind == "range" then
            local notes = S.Notes(sub)
            if #notes > 0 and lines[1] ~= r.title:GetText() then table.insert(lines, 1, r.title:GetText()) end
            for _, note in ipairs(notes) do lines[#lines + 1] = note end
        end
        return #lines > 0 and lines or nil
    end)
    self.record = r
end

-- A line of the column at `y`, on two lines when it is wider. Returns where the next one goes.
local function wrapped(fs, text, y, bottom)
    fs:SetWidth(0)
    fs:SetText(text)
    local height = fs:GetStringWidth() > LEFT_WIDTH and y + 30 <= bottom and 30 or 15
    fs.noRoom = y + height > bottom -- then it is only in the tooltip
    fs:SetShown(not fs.noRoom)
    W.Place(fs, 0, y, LEFT_WIDTH, height)
    return y + height
end

local function drawRecord(sub, q, peers)
    local r, e = V.record, sub.entry
    local info = S.Record(sub, q, peers)
    -- A button to the whole session is under a run of an activity.
    local bottom = sub.kind == "run" and sub.view.filter.kind and SHORT_HEIGHT or HEIGHT
    r.host:SetHeight(bottom)

    r.title:SetWidth(0)
    r.title:SetText(info.title)
    local two = r.title:GetStringWidth() > LEFT_WIDTH
    local down = two and 19 or 0
    r.title:SetWordWrap(two)
    W.Place(r.title, 0, 0, LEFT_WIDTH, two and 39 or 20)

    W.Place(r.first, 0, 20 + down, LEFT_WIDTH, 15)
    r.first:SetText(info.first)
    r.fullFirst = info.owned and W.FitName(r.first, info.owned, e.name, e.short, LEFT_WIDTH) or nil
    W.Place(r.second, 0, 35 + down, LEFT_WIDTH, 15)
    r.second:SetText(info.second)

    local has = info.none == nil
    r.none:SetShown(not has)
    r.number:SetShown(has)
    r.unit:SetShown(has)
    r.amount:SetShown(has)
    r.net:SetShown(has and info.net ~= nil)
    for i, fs in ipairs(r.lines) do
        fs.noRoom = nil
        fs:SetShown(has and info.lines[i] ~= nil)
    end
    local best = has and info.best or nil
    r.best:SetShown(best ~= nil)
    r.best.entry = best and best.entry or nil
    if not has then
        r.none:SetText(info.none)
        W.Place(r.none, 0, 58 + down, LEFT_WIDTH, 60)
        return
    end

    -- Gold has two numbers and two coins, so it is set smaller.
    local gold = q.tab == "gold"
    W.SetSize(r.number, gold and GOLD_NUMBER or NUMBER)
    r.number:ClearAllPoints()
    r.number:SetPoint("BOTTOMLEFT", r.host, "TOPLEFT", 0, -(77 + down))
    local number = gold and info.value and D.Full("gold", info.value, COIN) or info.number
    local used = W.Fit(r.number, number, 150)
    W.Fit(r.unit, info.unit, LEFT_WIDTH - used - 5)

    local y = 79 + down
    W.Place(r.amount, 0, y, LEFT_WIDTH, 15)
    r.amount:SetText(info.amount)
    y = y + 15
    if info.net then
        W.Place(r.net, 0, y, LEFT_WIDTH, 15)
        r.net:SetText(info.net)
        y = y + 15
    end
    y = y + 3
    for i, fs in ipairs(r.lines) do
        if info.lines[i] then y = wrapped(fs, info.lines[i], y, bottom) end
    end
    if best then
        W.Place(r.best, 0, y + 3)
        local width = W.Fit(r.best.label, best.text, 202)
        W.Place(r.best.label, 0, 0, width, 20)
        W.Place(r.best.arrow, width + 4, 6)
    end
end

---------------------------------------------------------------------------
-- Rows, shared by the two lists
---------------------------------------------------------------------------
local function rowText(row)
    row.label, row.share = W.Text(row, TEXT), W.Text(row, SMALL, "text.muted", "RIGHT")
    row.value, row.rate = W.Text(row, TEXT, nil, "RIGHT"), W.Text(row, SMALL, "text.muted", "RIGHT")
end

-- Places a row's text between `left` and the numbers, which end at `right`.
local function columns(row, height, left, right, share, value, rate)
    local x = right
    for _, col in ipairs({ { row.rate, rate }, { row.value, value }, { row.share, share } }) do
        local fs, width = col[1], col[2]
        fs:SetShown(width > 0)
        if width > 0 then
            x = x - width
            W.Place(fs, x, 0, width, height)
            x = x - 6
        end
    end
    W.Place(row.label, left, 0, math.max(20, x - left), height)
end

local function setText(row, item)
    row.label:SetText(item.text)
    row.share:SetText(item.share or "")
    row.value:SetText(item.value or "")
    row.rate:SetText(item.rate or "")
end

local function makeHeading(f)
    f.rule = W.Solid(f, "ARTWORK", "card.rule")
    f.rulePlain = { f.rule } -- stands aside for a theme's art for the rule
end

-- Draws the theme's art for the line under a heading, and not for any other row. Rows are
-- reused, so every fill goes through here.
local function skinRule(row, item)
    Theme:Skin(row, "rule", item.head and "card.artRule" or nil, row.rulePlain, row.rule)
end

-- A section heading with a thin line under it. `gap` is the space above.
local function fillHeading(row, item, height)
    local gap = height - 20
    columns(row, 15, 0, COLUMN, 0, 0, 0)
    local width = COLUMN
    if item.value then
        row.value:SetShown(true)
        local value = W.Fit(row.value, item.value, 190)
        W.Place(row.value, COLUMN - value, gap, value, 15)
        width = COLUMN - value - 6
    end
    W.Place(row.label, 0, gap, width, 15)
    W.Place(row.rule, 0, gap + 17, COLUMN, 1)
    row.rule:Show()
    Theme:TextColor(row.label, "text.heading")
    Theme:TextColor(row.value, "text.muted")
end

---------------------------------------------------------------------------
-- Middle: the breakdown, the zones or the run
---------------------------------------------------------------------------
local function rowHeight(item, index)
    if item.head then return index == 1 and 20 or 24 end
    if item.note then return (index == 1 or item.tall) and 34 or 20 end
    return item.link and 22 or item.total and 21 or 18
end

local function makeRow(row)
    makeHeading(row)
    rowText(row)
    row.bg = W.Solid(row, "BACKGROUND", "card.rowActive")
    row.bg:SetAllPoints()
    row.hover = W.Highlight(row, "card.rowHover")
    row.swatch = row:CreateTexture(nil, "ARTWORK")
    W.Tooltip(row, function(self)
        local item = self.item
        if not item or item.note then return nil end
        if item.tip then return type(item.tip) == "function" and item.tip() or item.tip end
        if item.head then return (self.full or W.IsCut(self.label)) and { item.text } or nil end
        if item.link then return nil, item.link end
        if not (W.IsCut(self.label) or W.IsCut(self.value) or W.IsCut(self.rate)) then return nil end
        return { item.text, item.value, item.rate }
    end)
    row:SetScript("OnClick", function(self)
        if self.item.faction then ns.History:SetFaction(self.item.faction) end
        if self.item.link then linkItem(self.item.link) end
    end)
end

local function fillRow(row, item, height)
    setText(row, item)
    skinRule(row, item)
    local clickable = item.faction ~= nil or item.link ~= nil
    row.hover:SetAlpha(clickable and 1 or 0)
    row.bg:SetShown(item.on == true)
    row.swatch:SetShown(item.color ~= nil or item.faction ~= nil)
    row.rule:SetShown(item.total == true)
    row.label:SetWordWrap(item.note == true)
    row.full = nil
    if item.head then
        fillHeading(row, item, height)
        -- Too long with its owner's name: that one is shortened, and the tooltip has it in full.
        if item.owned then row.full = W.FitName(row.label, item.owned, item.owner, item.short, COLUMN) end
        return
    end
    Theme:TextColor(row.label, (item.note or item.muted) and "text.muted" or "text.body")
    Theme:TextColor(row.value, item.muted and "text.muted" or "text.value")
    if item.time then
        row.share:SetText(item.time)
        columns(row, height, 0, COLUMN, 56, item.value and 80 or 0, 0)
    elseif item.color then
        row.swatch:SetColorTexture(item.color[1], item.color[2], item.color[3])
        W.Place(row.swatch, 0, 5, 8, 8)
        columns(row, height, 14, COLUMN, item.share and 34 or 0, 78, item.share and 70 or 56)
    elseif item.faction then
        row.swatch:SetColorTexture(Theme:Color(item.on and "controls.factionOn" or "controls.factionOff"))
        W.Place(row.swatch, 3, 5, 8, 8)
        columns(row, height, 17, COLUMN - 3, 0, 54, 60)
    elseif item.wide then
        columns(row, height, 0, COLUMN, 0, 90, 0)
    elseif item.note then
        columns(row, height, 0, COLUMN, 0, 0, 0)
    elseif item.link then
        columns(row, height, 3, COLUMN, item.share and 34 or 0, 0, 0)
    else
        columns(row, height, 0, COLUMN, 0, 80, 70)
        if item.total then W.Place(row.rule, 0, 1, COLUMN, 1) end
    end
end

---------------------------------------------------------------------------
-- Right: the places, or the runs
---------------------------------------------------------------------------
local CARD, CARD_GAP = 27, 3

local function cardHeight(item)
    if item.head then return 20 end
    if item.note then return 34 end
    return item.outside and 24 or CARD + CARD_GAP
end

local function isCard(item) return item.entry ~= nil or item.place ~= nil end

-- What a card or the line below the cards earned: `m` is from HistorySubject.Measure.
local function amountText(m)
    local q, v = V.q, S.Value(m, V.q)
    if not m.known then return D.GREY .. "not recorded|r" end
    if m.n == 0 then return D.GREY .. "none|r" end
    if v == nil then return Format.NONE end
    return (v < 0 and D.RED or Theme:Code("text.value")) .. D.Short(Stat(q), v) .. (q.perHour and "/hr" or "") .. "|r"
end

-- The length of a run and how it went.
local function runNote(e)
    local r = e.record
    local result
    if r.kind == "battleground" then
        result = r.result == "left" and D.GREY .. "Left|r" or Format.Result(r, D.GREY)
    else
        local killed, all = D.BossCount(e)
        if killed and killed < all and not D.IsLive(e) then
            result = killed .. "/" .. all
        else
            result = Format.Deaths(r.stats.deaths)
        end
    end
    return Format.Duration(r.played) .. (result and result ~= "" and "  " .. result or "")
end

-- The texts of a card are made when it shows: a range can have hundreds of runs, and this redraws every second.
local function cardTexts(item)
    local q = V.q
    if item.place then
        local x = item.place
        item.text, item.share = x.text, S.Plural(x.runs, "run")
        item.value = amountText(x.m)
        return x.kind
    end
    local e = item.entry
    local r = e.record
    local m = S.Measure(S.Of(V.sub.view, e), Stat(q), q.faction)
    if item.dated then
        item.text, item.share = D.When(e), runNote(e)
    else
        local start = D.Start(e)
        item.text = tostring(r.name or "Run")
        local when = start > 0 and (item.day and D.DayShort(e) or date("%H:%M", start)) .. "  " or ""
        item.share = when .. runNote(e)
    end
    item.value = amountText(m)
    return r.kind
end

local function cardTip(self)
    local item = self.item
    if not item or item.head or item.note then return nil end
    if item.outside then return OUTSIDE_TIP end
    if item.place then
        local x = item.place
        return { x.text, S.Plural(x.runs, "run") .. ", " .. Format.Duration(x.played), "Show only these runs" }
    end
    local e = item.entry
    return { (e.who and e.who .. ", " or "") .. tostring(e.record.name or "Run"),
        D.When(e) .. ", " .. Format.Duration(e.record.played) .. D.ResultText(e),
        item.on and "This is the open one." or "Open this run" }
end

local function makeCard(row)
    makeHeading(row)
    rowText(row)
    row.bg = W.Solid(row, "BACKGROUND", "card.run")
    row.bg:SetPoint("TOPLEFT")
    row.bg:SetPoint("BOTTOMRIGHT", 0, CARD_GAP)
    row.cardPlain = { row.bg } -- stands aside for a theme's art for the card
    row.hover = W.Highlight(row, "card.runHover", 0, CARD_GAP)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    Theme:TexCoord(row.icon, "chrome.iconCrop")
    W.Place(row.icon, 7, 5, 17, 17)
    W.Tooltip(row, cardTip)
    row:SetScript("OnClick", function(self)
        local item = self.item
        if item.place then ns.History:SetWhat(item.place.kind, item.place.place)
        elseif item.entry then ns.History:SelectEntry(item.entry) end
    end)
end

local function fillCard(row, item, height)
    local card = isCard(item)
    local kind = card and cardTexts(item)
    setText(row, item)
    skinRule(row, item)
    Theme:Skin(row, "card", card and (item.on and "card.artRunActive" or "card.artRun") or nil, row.cardPlain, row.bg)
    row.hover:SetAlpha(card and 1 or 0)
    row.bg:SetShown(card)
    row.icon:SetShown(card)
    row.rule:Hide()
    row.label:SetWordWrap(item.note == true)
    if item.head then fillHeading(row, item, height) return end
    Theme:TextColor(row.label, card and "text.runLink" or "text.muted")
    Theme:TextColor(row.value, item.outside and "text.muted" or "text.value")
    if item.note then columns(row, height, 0, COLUMN, 0, 0, 0) return end
    if item.outside then
        row.share:SetShown(true)
        row.value:SetShown(true)
        row.rate:SetShown(false)
        W.Place(row.label, 30, 0, 104, height)
        W.Place(row.share, 140, 0, 50, height)
        local width = W.Fit(row.value, item.value, 90)
        W.Place(row.value, COLUMN - 8 - width, 0, width, height)
        return
    end
    Theme:Texture(row.bg, item.on and "card.runActive" or "card.run")
    local icon = kind == "battleground" and Format.PvPIcon()
        or Theme:String("chrome.runIcons." .. tostring(kind)) or Theme:String("chrome.runIcons.manual") or ""
    row.icon:SetTexture("Interface\\Icons\\" .. icon)
    row.share:SetShown(true)
    row.value:SetShown(true)
    row.rate:SetShown(false)
    -- The value takes the right edge; the name gives way to what follows it.
    local value = W.Fit(row.value, item.value, 90)
    W.Place(row.value, COLUMN - 8 - value, 0, value, CARD)
    local room = COLUMN - 8 - value - 8 - 30
    row.share:SetWidth(0)
    local note = math.ceil(row.share:GetStringWidth() or 0) + 2
    local name = W.Fit(row.label, item.text, math.max(20, room - note - 8))
    W.Place(row.label, 30, 0, name, CARD)
    W.Place(row.share, 30 + name + 8, 0, math.max(1, math.min(note, room - name - 8)), CARD)
end

local function placeItems(sub, q)
    local what = q.tab == "rep" and "reputation" or D.TEXT[Stat(q)].earned
    local items = { { head = true, text = "Places by " .. what .. (q.perHour and " per hour" or "") } }
    for _, x in ipairs(S.Places(sub.view, q)) do items[#items + 1] = { place = x } end
    if #items == 1 then
        items[2] = { note = true, text = sub.view.from and "No dungeons or battlegrounds in this time."
            or "No dungeons or battlegrounds yet. They show up here by themselves." }
    end
    return items
end

local function runCard(sub, e, dated)
    return { entry = e, dated = dated, on = sub.kind == "run" and e.record == sub.record }
end

-- Every run of the activity picked, newest first.
local function activityItems(sub)
    local items = { { head = true, text = "These runs, newest first" } }
    local dated = sub.view.filter.place ~= nil -- one place: the name would be the same on every card
    for _, e in ipairs(sub.view.runs) do
        local item = runCard(sub, e, dated)
        item.day = true -- they span many days: the day instead of the time
        items[#items + 1] = item
    end
    return items
end

local function sessionItems(sub, q)
    local v, session = sub.view, sub.entry.session
    local block, whole = v.blocks[session], nil
    local items = { { head = true, text = "Runs in this session" } }
    for _, e in ipairs(block or v.own[sub.entry.char]) do
        if e.session == session then
            if e.kind == "run" then items[#items + 1] = runCard(sub, e) else whole = e end
        end
    end
    local runs = #items - 1
    if runs == 0 then
        items[2] = { note = true, text = "No dungeons or battlegrounds in this one." }
        return items
    end
    items[1].value = Format.Number(runs)
    local rest = S.Outside(whole or { record = session }, q)
    if rest then
        local value = D.GREY .. (rest.n and "none|r" or "not recorded|r")
        if rest.n and rest.n ~= 0 then
            value = (rest.n < 0 and D.RED or "") .. D.Short(Stat(q), rest.n) .. (rest.n < 0 and "|r" or "") .. (q.perHour and " in total" or "")
        end
        items[#items + 1] = { outside = true, text = "Outside the runs", share = Format.Duration(rest.played), value = value }
    end
    return items
end

---------------------------------------------------------------------------
-- The switch over the middle column: where the amounts came from, and for a range or session its zones,
-- for a run the run itself.
local function makeSwitch(self, f)
    self.switch = ns.HistoryChart.Segments(f, MIDDLE + COLUMN, SWITCH_TOP, PAGES,
        function(page)
            if self.isRun then
                self.runPage = page
            else
                if page == "zones" and self.switch.zones.reason then return end
                self.page = page
            end
            ns.History:Redraw()
        end)
    local zones = self.switch.zones
    if zones.SetMotionScriptsWhileDisabled then zones:SetMotionScriptsWhileDisabled(true) end -- it says why it is greyed
    W.Tooltip(zones, function(b) return b.reason end)
end

function V:Create(f)
    makeRecord(self, f)
    makeSwitch(self, f)
    self.breakdown = W.List(f, MIDDLE, PAGE_TOP, COLUMN, TOP + HEIGHT - PAGE_TOP, { rows = 12, make = makeRow, fill = fillRow, height = rowHeight })
    self.runs = W.List(f, RIGHT, TOP, COLUMN, HEIGHT, { rows = 8, make = makeCard, fill = fillCard, height = cardHeight })
end

local function drawSwitch(self, sub, q)
    local run = sub.kind == "run"
    local reason = nil
    if not run then
        if sub.view.filter.kind then reason = NO_ZONES_ACTIVITY
        elseif not ns.HistoryZones.Has(q.tab) then reason = NO_ZONES_STAT end
    end
    local page = "breakdown"
    if run then
        if self.runPage == "run" then page = "run" end
    elseif self.page == "zones" and not reason then -- greyed, the choice is kept for later
        page = "zones"
    end
    self.isRun = run
    local x = MIDDLE
    for _, p in ipairs(PAGES) do
        local shown = p.key == "breakdown" or (p.key == "run") == run
        self.switch[p.key]:SetShown(shown)
        if shown then
            W.Place(self.switch[p.key], x, SWITCH_TOP)
            x = x + p.width - 1 -- neighbours share a border
        end
    end
    ns.HistoryChart.SetActive(self.switch, page)
    local zones = self.switch.zones
    zones.reason = reason
    zones:SetEnabled(reason == nil)
    zones:SetAlpha(reason and Theme:Number("controls.disabledAlpha", 1) or 1)
    return page
end

-- `sub` is what the window shows (HistorySubject), and `peers` the records a session or run is compared with.
function V:Draw(sub, q, peers)
    self.sub, self.q = sub, q
    local v, e = sub.view, sub.entry
    local filter = v.filter
    local range = sub.kind == "range"
    drawRecord(sub, q, peers)

    -- What the lists are about: the lists start at the top for another one, and keep their place otherwise.
    local covered = table.concat({ tostring(v.all), tostring(v.key), tostring(filter.range), tostring(filter.back or 0),
        tostring(filter.kind), filter.place and D.PlaceLabel(filter.place) or "" }, "|")
    local about = sub.record or covered

    local page = drawSwitch(self, sub, q)
    if self.shownAbout ~= about or self.shownTab ~= Stat(q) or self.shownPage ~= page then self.breakdown.offset = 0 end
    if page == "zones" then
        self.breakdown:Set(ns.HistoryZones.Page(sub, q))
    elseif page == "run" then
        self.breakdown:Set(D.RunPage(v.own[e.char], e))
    else
        -- Lifetime jumps are of one character and all time.
        local lifetime = nil
        if q.tab == "jumps" and range and filter.range == "all" and not filter.kind and not v.all then
            lifetime = ns.Jumps:ForCharacter(ns.db.characters[v.key])
        end
        self.breakdown:Set(S.Breakdown(sub, q, GetMaxPlayerLevel and GetMaxPlayerLevel() or nil, lifetime))
    end

    local items, listed
    if range and not (filter.kind and filter.place) then
        items, listed = placeItems(sub, q), covered
    elseif range or filter.kind then
        items, listed = activityItems(sub), covered
    else
        items, listed = sessionItems(sub, q), e.session
    end
    local height = range and HEIGHT or SHORT_HEIGHT
    self.runs:SetArea(TOP, height)
    local moved = self.shownListed ~= listed or self.shownTab ~= Stat(q)
    if moved then self.runs.offset = 0 end
    self.runs:Set(items)
    local open = sub.kind == "run" and sub.record or nil
    if open and (moved or self.shownOpen ~= open) then
        for i, item in ipairs(items) do
            if item.on then self.runs:Reveal(i, math.floor((height - 20) / (CARD + CARD_GAP))) end
        end
    end
    self.shownAbout, self.shownTab, self.shownPage, self.shownListed, self.shownOpen = about, Stat(q), page, listed, open
end
