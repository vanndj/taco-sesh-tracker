-- Taco Sesh Tracker: the three columns under the history chart: the selected record's numbers,
-- where they came from, and the runs of its session.
local _, ns = ...
local V = {}
ns.HistoryDetails = V

local Stats, Format, D, F, W, Theme = ns.Stats, ns.Format, ns.HistoryData, ns.HistoryFilter, ns.Widgets, ns.Theme

local LEFT, MIDDLE, RIGHT = 20, 248, 533
local LEFT_WIDTH, COLUMN = 210, 267
local TOP, HEIGHT = 304, 200
local SWITCH_TOP, PAGE_TOP = 302, 324 -- the switch over the middle column, and the shorter list under it
-- The pages of the middle column, left to right: at most four of them at a time.
local PAGES = { { key = "earnings", text = "Earnings", width = 62 }, { key = "zones", text = "Zones", width = 50 },
    { key = "run", text = "This run", width = 60 }, { key = "totals", text = "Totals", width = 52 },
    { key = "zonetotals", text = "Zone totals", width = 80 } }
local TEXT, SMALL = "body", "small"
local NUMBER, GOLD_NUMBER, COIN = 18, 16, 12 -- sizes of the main number, on the gold tab, and of its coins

local function grey(text) return D.GREY .. text .. "|r" end

local function linkItem(link)
    if not (IsModifiedClick and IsModifiedClick("CHATLINK")) then return end
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
    if insert then insert(link) end
end

---------------------------------------------------------------------------
-- Left: the record
---------------------------------------------------------------------------
local function makeRecord(self, f)
    local r = {}
    local host = CreateFrame("Frame", nil, f)
    W.Place(host, LEFT, TOP, LEFT_WIDTH, HEIGHT)
    host:EnableMouse(true) -- for the tooltip
    W.PassDrag(host)
    local function line(name, font, color, y, height)
        r[name] = W.Text(host, font, color)
        W.Place(r[name], 0, y, LEFT_WIDTH, height)
        return r[name]
    end
    line("title", "title", "text.detailTitle", 0, 20)
    line("status", TEXT, "text.muted", 20, 15)
    line("played", TEXT, "text.muted", 35, 15)
    r.number = W.Text(host, "large")
    r.number:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, -77)
    r.unit = W.Text(host, TEXT, "text.muted")
    r.unit:SetPoint("BOTTOMLEFT", r.number, "BOTTOMRIGHT", 5, 1)
    line("second", TEXT, nil, 79, 15)
    line("net", SMALL, nil, 94, 15) -- small: it is the longest line
    line("compare", TEXT, nil, 0, 15)
    r.compare:SetWordWrap(true) -- naming the place can take two lines
    r.compare:SetJustifyV("TOP")
    line("rank", TEXT, "text.muted", 0, 45)
    r.rank:SetWordWrap(true)
    r.rank:SetJustifyV("TOP")
    r.host = host
    -- The full text of whatever was cut off.
    W.Tooltip(host, function()
        local lines = {}
        for _, name in ipairs({ "title", "status", "played", "number", "second", "net", "compare", "rank" }) do
            if name == "status" and r.fullStatus then lines[#lines + 1] = r.fullStatus
            elseif r[name]:GetText() ~= "" and W.IsCut(r[name]) then lines[#lines + 1] = r[name]:GetText() end
        end
        return #lines > 0 and lines or nil
    end)
    self.record = r
end

local function drawRecord(e, peers)
    local r, q = V.record, V.q
    local info = D.Record(e, q, peers)
    for _, name in ipairs({ "title", "status", "played", "second", "net", "compare", "rank" }) do r[name]:SetText(info[name] or "") end
    r.fullStatus = info.owned and W.FitName(r.status, info.owned, e.name, e.short, LEFT_WIDTH) or nil
    r.number:SetShown(info.number ~= nil)
    r.unit:SetShown(info.number ~= nil)
    if info.number then
        -- Gold has two numbers and two coins, so it is set smaller.
        local gold = q.tab == "gold"
        W.SetSize(r.number, gold and GOLD_NUMBER or NUMBER)
        local number = gold and D.Full("gold", D.Value(e, q), COIN) or info.number
        local used = W.Fit(r.number, number, LEFT_WIDTH - 45)
        W.Fit(r.unit, info.unit, LEFT_WIDTH - used - 5)
    end
    local y = info.net and 114 or 99 -- the net line only takes room when it is there
    r.compare:SetWidth(0)
    local height = r.compare:GetStringWidth() > LEFT_WIDTH and 30 or 15
    W.Place(r.compare, 0, y, LEFT_WIDTH, height)
    W.Place(r.rank, 0, y + height, LEFT_WIDTH, 45)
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
    columns(row, 15, 0, COLUMN, 0, 110, 0)
    W.Place(row.label, 0, gap, item.value and COLUMN - 116 or COLUMN, 15)
    W.Place(row.value, COLUMN - 110, gap, 110, 15)
    W.Place(row.rule, 0, gap + 17, COLUMN, 1)
    row.rule:Show()
    Theme:TextColor(row.label, "text.heading")
    Theme:TextColor(row.value, "text.muted")
end

---------------------------------------------------------------------------
-- Middle: the breakdown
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
        columns(row, height, 14, COLUMN, 34, 78, 70)
    elseif item.faction then
        row.swatch:SetColorTexture(Theme:Color(item.on and "controls.factionOn" or "controls.factionOff"))
        W.Place(row.swatch, 3, 5, 8, 8)
        columns(row, height, 17, COLUMN - 3, 0, 54, 60)
    elseif item.wide then
        columns(row, height, 0, COLUMN, 0, 90, 0)
    elseif item.note or item.link then
        columns(row, height, item.link and 3 or 0, COLUMN, 0, 0, 0)
    else
        columns(row, height, 0, COLUMN, 0, 80, 70)
        if item.total then W.Place(row.rule, 0, 1, COLUMN, 1) end
    end
end

---------------------------------------------------------------------------
-- Right: the runs
---------------------------------------------------------------------------
local CARD, CARD_GAP = 27, 3

local function runHeight(item)
    return item.head and 20 or item.note and 34 or CARD + CARD_GAP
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
    W.Place(row.icon, 8, 5, 18, 18)
    row.back = W.Triangle(row, "left", 4)
    W.Place(row.back, 12, 10)
    W.Tooltip(row, function(self)
        local e = self.item and self.item.entry
        if not e or e.kind ~= "run" then return nil end
        local lines = D.BarLines(e, { tab = V.q.tab, faction = V.q.faction, perHour = true })
        lines[e.who and 5 or 4] = nil
        return lines
    end)
    row:SetScript("OnClick", function(self) if self.item.entry then ns.History:SelectEntry(self.item.entry, true) end end)
end

local function fillCard(row, item, height)
    setText(row, item)
    skinRule(row, item)
    local e = item.entry
    Theme:Skin(row, "card", e ~= nil and (item.on and "card.artRunActive" or "card.artRun") or nil, row.cardPlain, row.bg)
    local isRun = e ~= nil and e.kind == "run"
    row.hover:SetAlpha(e and 1 or 0)
    row.bg:SetShown(e ~= nil)
    row.icon:SetShown(isRun)
    row.back:SetShown(e ~= nil and not isRun)
    row.rule:Hide()
    row.label:SetWordWrap(item.note == true)
    if item.head then fillHeading(row, item, height) return end
    Theme:TextColor(row.label, isRun and "text.runLink" or e and "text.value" or "text.muted")
    Theme:TextColor(row.value, "text.value")
    if not e then columns(row, height, 0, COLUMN, 0, 0, 0) return end
    Theme:Texture(row.bg, item.on and "card.runActive" or "card.run")
    columns(row, CARD, isRun and 32 or 24, COLUMN - 8, isRun and 44 or 0, isRun and 62 or 0, 0)
    if not isRun then return end
    local icon = e.record.kind == "battleground" and Format.PvPIcon()
        or Theme:String("chrome.runIcons." .. tostring(e.record.kind)) or Theme:String("chrome.runIcons.manual") or ""
    row.icon:SetTexture("Interface\\Icons\\" .. icon)
    -- The length, and how the run went, follow the name.
    local room = COLUMN - 8 - 62 - 6 - 32
    local length = W.Fit(row.share, item.share, 100)
    local name = W.Fit(row.label, item.text, room - length - 8)
    W.Place(row.label, 32, 0, name, CARD)
    W.Place(row.share, 32 + name + 8, 0, length, CARD)
end

-- The session's runs as list items, after a way back to the session when one is selected.
local function runItems(e, entries)
    local session = e.session
    local items = {}
    local runs = {}
    for _, x in ipairs(entries) do
        if x.session == session then
            if x.kind == "run" then runs[#runs + 1] = x elseif e.kind == "run" then items[2] = { text = "Whole session", entry = x } end
        end
    end
    if #runs == 0 then return { { head = true, text = "Runs" }, { note = true, text = "No dungeons or battlegrounds." } } end
    items[1] = { head = true, text = "Runs in this session" }
    items.pinned = #items
    for _, x in ipairs(runs) do
        local n, value = D.Amount(x.record.stats, V.q.tab, V.q.faction), nil
        if n == 0 then
            value = grey("none")
        elseif V.q.tab == "loot" then
            value = Format.Number(n)
        else
            local rate = Stats.PerHour(n, Stats.Active(x.record))
            value = rate and ((rate < 0 and D.RED or Theme:Code("text.value")) .. D.Short(V.q.tab, rate) .. "/hr|r") or Format.NONE
        end
        local note = Format.Result(x.record, D.GREY)
        if x.record.kind ~= "battleground" then note = Format.Deaths(x.record.stats.deaths) or "" end
        local length = Format.Duration(x.record.played) .. (note ~= "" and "  " .. note or "")
        items[#items + 1] = { text = tostring(x.record.name or "Run"), share = length, value = value,
            entry = x, on = x.record == e.record }
    end
    return items
end

---------------------------------------------------------------------------
-- The switch over the middle column: where the amounts came from; for a session, its zones; for a run,
-- the run itself; and while the filter strip is open, the totals and the zones of all of them.
local function makeSwitch(self, f)
    self.switch = ns.HistoryChart.Segments(f, MIDDLE + COLUMN, SWITCH_TOP, PAGES,
        function(page)
            self.page = page
            ns.History:Redraw()
        end)
end

function V:Create(f)
    makeRecord(self, f)
    makeSwitch(self, f)
    self.breakdown = W.List(f, MIDDLE, TOP, COLUMN, HEIGHT, { rows = 11, make = makeRow, fill = fillRow, height = rowHeight })
    -- Shorter, for the buttons below it.
    self.runs = W.List(f, RIGHT, TOP, COLUMN, HEIGHT - 30, { rows = 6, make = makeCard, fill = fillCard, height = runHeight })
end

-- `e` is the selected entry, `entries` all those of its character, `block` those of its session,
-- and `peers` the records it is compared with. `view` and `total` are for the totals page; `total`
-- is nil while the filter strip is closed. Without `e` nothing fits the filter, and only the totals are left.
function V:Draw(e, q, entries, block, peers, view, total)
    self.q = q
    self.record.host:SetShown(e ~= nil)
    self.runs.frame:SetShown(e ~= nil)
    if e then drawRecord(e, peers) end
    -- The lists start at the top for another record or tab, and keep their place otherwise.
    local record = e and e.record
    local sameRecord = self.shownRecord == record
    local isRun = e ~= nil and e.kind == "run"
    -- A type of run or a place leaves no whole sessions, and zones are only known of those.
    local can = { earnings = e ~= nil, zones = e ~= nil and not isRun, run = isRun, totals = total ~= nil,
        zonetotals = total ~= nil and total.sessions > 0 and not view.filter.kind }
    local page = self.page
    if not can[page or ""] then page = (not e or page == "zonetotals" and total) and "totals" or "earnings" end
    if page == "totals" or page == "zonetotals" then sameRecord = self.shownView == view.filter and self.shownAll == view.all end
    if not sameRecord or self.shownPage ~= page or (page ~= "run" and self.shownTab ~= q.tab) then self.breakdown.offset = 0 end
    self.shownPage = page
    local switched = e ~= nil or can.zonetotals
    local x = MIDDLE
    for _, p in ipairs(PAGES) do
        local shown = switched and can[p.key]
        self.switch[p.key]:SetShown(shown)
        if shown then
            W.Place(self.switch[p.key], x, SWITCH_TOP)
            x = x + p.width - 1 -- neighbours share a border
        end
    end
    ns.HistoryChart.SetActive(self.switch, page)
    local top = switched and PAGE_TOP or TOP
    self.breakdown:SetArea(top, TOP + HEIGHT - top)
    if page == "totals" then
        self.breakdown:Set(total and total.sessions > 0 and F.TotalsPage(view, total, q) or {})
    elseif page == "zonetotals" then
        self.breakdown:Set(ns.HistoryZones.TotalsPage(view, total, q))
    elseif page == "zones" then
        self.breakdown:Set(ns.HistoryZones.SessionPage(e, q))
    elseif page == "run" then
        self.breakdown:Set(D.RunPage(entries, e))
    else
        local lifetime = q.tab == "jumps" and ns.Jumps:ForCharacter(ns.db.characters[e.char]) or nil
        self.breakdown:Set(D.Breakdown(e, q, GetMaxPlayerLevel and GetMaxPlayerLevel() or nil, lifetime, entries))
    end
    self.shownTab, self.shownView, self.shownAll = q.tab, view.filter, view.all
    if not e then
        self.shownRecord = nil
        return
    end
    if self.shownSession ~= e.session then self.runs.offset = 0 end
    local items = runItems(e, block)
    self.runs:Set(items)
    if self.shownRecord ~= record then
        for i, item in ipairs(items) do
            if item.on then self.runs:Reveal(i, 6 - items.pinned) end
        end
    end
    self.shownRecord, self.shownSession = record, e.session
end
