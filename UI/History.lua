-- Taco Sesh Tracker: history window. Stat tabs on top, a chart of the character's sessions or
-- runs, and below it the selected one: its numbers, where they came from, and its runs.
-- HistoryData does the math and wording; HistoryChart and HistoryDetails draw the chart and the
-- three columns under it. HistoryFilter picks the records and adds them up, for the strip over the
-- chart (HistoryBar) and the totals page.
local _, ns = ...
local H = ns:NewModule("History")

local Stats, Format, D, W, Theme = ns.Stats, ns.Format, ns.HistoryData, ns.Widgets, ns.Theme
local F, Chart, Details, Bar = ns.HistoryFilter, ns.HistoryChart, ns.HistoryDetails, ns.HistoryBar

local WIDTH, HEIGHT = 820, 520
local LEFT, BOTTOM = 20, 504
local RIGHT, COLUMN = 533, 267 -- the right column, as in HistoryDetails
local PICKER, STEP_WIDTH, PICK_WIDTH = 200, 58, 232 -- the session picker in the header
local PICK_WIDEST = 340 -- it takes what the character button leaves, up to this
local TAB_WIDTH, TAB_GAP, TAB_ICON, TAB_TEXT = 125, 6, 24, 37 -- six tabs across; TAB_TEXT is where their text starts
local TEXT, SMALL = "body", "small"

local function iconPath(name) return "Interface\\Icons\\" .. name end

-- What the window is set to; see HistoryData.
H.q = { tab = "xp", faction = nil, perHour = true, scope = "sessions", session = nil }
H.chart, H.bar = Chart, Bar
H.filter, H.all = F.New(), false -- see HistoryFilter; `all`: every character

local function grey(text) return D.GREY .. text .. "|r" end

local function number(v, default)
    if type(v) == "number" then return v end
    return default
end

---------------------------------------------------------------------------
-- Selection
---------------------------------------------------------------------------
function H:CharacterKey()
    return self.charKey or ns.playerKey
end

-- What the window covers (HistoryFilter.View). `fresh` looks at every record again.
function H:View(fresh)
    self.view = F.View(not fresh and self.view or nil, { all = self.all, key = self:CharacterKey(), filter = self.filter })
    return self.view
end

-- The sessions that fit the filter, open one first, then newest first, each followed by its runs.
function H:Entries()
    return self:View().entries
end

-- Whether the strip with the filter and the totals shows. Without any session left in the
-- history, the archive's totals are all there is.
function H:IsOpen(v)
    return self.open == true or self.all or F.Active(self.filter) or (#v.entries == 0 and F.Totals(v).sessions > 0)
end

local function setFactionOf(e)
    local top = e and Stats.TopRep(e.record.stats)
    if top then H.q.faction = top.id end
end

-- A session that has only just begun, with nothing in it yet.
local function justBegun(e)
    if not e.current or (tonumber(e.record.played) or 0) >= D.SHORT or #(e.record.runs or {}) > 0 then return false end
    if Stats.TopRep(e.record.stats) then return false end
    for _, tab in ipairs(D.TABS) do if D.Amount(e.record.stats, tab) ~= 0 then return false end end
    return true
end

-- The stat looked at last, or else the first one the selected record earned.
local function rememberedTab(e)
    local tab = ns.db.settings.historyTab
    for _, known in ipairs(D.TABS) do if tab == known then return tab end end
    return D.FirstTab(e)
end

-- The newest session, or run when only some runs are shown. An empty one that has just begun is
-- passed over when there is another.
function H:SelectNewest()
    local entries, q = self:Entries(), self.q
    q.scope, q.session, q.faction = "sessions", nil, nil
    local sessions = self.view.sessions
    self.selected = sessions[2] and justBegun(sessions[1]) and sessions[2] or entries[1]
    if self.filter.kind and entries[1] then
        self.selected, q.scope = D.PickRun(entries, nil, q), "runs"
    end
    q.tab = rememberedTab(self.selected)
    setFactionOf(self.selected)
    Chart.offset = nil
end

-- The totals page comes with the strip, and goes with it. From a session's zones it is the zones' one.
local function totalsPage(on)
    local page = Details.page
    local zones = page == "zones" or page == "zonetotals"
    if on then
        Details.page = zones and "zonetotals" or "totals"
    elseif page == "totals" or page == "zonetotals" then
        Details.page = zones and "zones" or nil
    end
end

-- F.ALL for all characters.
function H:SetCharacter(key)
    local all = key == F.ALL
    if all ~= self.all then totalsPage(all or self.open or F.Active(self.filter)) end
    self.all = all
    if not all then self.charKey = key end
    self:SelectNewest()
    self:Redraw()
end

---------------------------------------------------------------------------
-- The filter
---------------------------------------------------------------------------
function H:OpenFilter()
    self.open = true
    totalsPage(true)
    self:Redraw()
end

-- Keeps the selected record if it still fits. `toRuns`: show the chart's runs, which is what was picked.
local function filterChanged(self, toRuns)
    local entries, q, was = self:Entries(), self.q, self.selected
    q.session, Chart.offset = nil, nil
    if toRuns then q.scope = "runs" elseif not was then q.scope = "sessions" end
    local e = was and self.view.byRecord[was.record]
    if not e or e.kind ~= (q.scope == "runs" and "run" or "session") then
        e = q.scope == "runs" and D.PickRun(entries, was, q) or entries[1]
    end
    if e and e.kind == "session" then q.scope = "sessions" end
    self.selected, self.reveal = e, true
    self:Redraw()
end

local function setFilter(self, filter)
    if not self.open and not F.Active(self.filter) then totalsPage(true) end
    self.filter, self.open = filter, true
end

function H:SetRange(range)
    setFilter(self, { range = range, kind = self.filter.kind, place = self.filter.place })
    filterChanged(self, self.filter.kind ~= nil and self.q.scope == "runs")
end

-- A type of run, one place of it, or neither for everything.
function H:SetWhat(kind, place)
    setFilter(self, { range = self.filter.range, kind = kind, place = place })
    filterChanged(self, kind ~= nil)
end

-- Back to everything, with the strip closed.
function H:ClearFilter()
    self.filter, self.open = F.New(), false
    totalsPage(self.all)
    filterChanged(self, false)
end

-- `within`: the run was opened from its session, so the chart keeps to that session's runs.
function H:SelectEntry(e, within)
    self.selected = e
    if e then
        local scope = e.kind == "run" and "runs" or "sessions"
        local session = self.q.session
        if scope == "sessions" then session = nil elseif within then session = e.session end
        if self.q.scope ~= scope or self.q.session ~= session then
            self.q.scope, self.q.session = scope, session
            Chart.offset = nil
        end
        self.reveal = true
    end
    self:Redraw()
    return e
end

function H:Select(index)
    return self:SelectEntry(self:Entries()[index])
end

-- The sessions of the list, and where the selected one (or the selected run's) is in it.
function H:Sessions()
    local v = self:View()
    return v.sessions, self.selected and v.position[self.selected.session]
end

function H:PickSession(record)
    for _, e in ipairs(self:Sessions()) do
        if e.record == record then return self:SelectEntry(e) end
    end
end

-- Positive steps go to older ones.
function H:StepSession(step)
    local list, at = self:Sessions()
    local e = at and list[at + step]
    if e then self:SelectEntry(e) end
end

function H:SetTab(tab)
    if tab == self.q.tab then return end
    self.q.tab, ns.db.settings.historyTab = tab, tab
    if tab == "rep" then setFactionOf(self.selected) end
    Chart.offset = nil
    self:Redraw()
end

function H:SetFaction(id)
    self.q.faction = id
    Chart.offset = nil
    self:Redraw()
end

function H:SetPerHour(perHour)
    self.q.perHour = perHour
    self.reveal = true
    self:Redraw()
end

function H:SetScope(scope)
    local e = self.selected
    local kind = scope == "runs" and "run" or "session"
    if not e or (self.q.scope == scope and e.kind == kind and not self.q.session) then return end
    local entries, target = self:Entries(), nil
    if scope == "runs" and self.q.session then
        target = self.view.byRecord[e.record] or D.PickRun(entries, e, self.q) -- from one session's runs to all of them
    elseif scope == "runs" then
        target = D.PickRun(entries, e, self.q)
    else
        for _, x in ipairs(entries) do
            if x.kind == "session" and x.record == e.session then target = x end
        end
    end
    self.q.scope, self.q.session = scope, nil
    self.selected = target or e -- without any run the session stays selected
    Chart.offset = nil
    self:Redraw()
end

-- Positive steps go to older ones.
function H:ScrollChart(step)
    if not self.selected then return end
    Chart.offset, Chart.anchor = math.max(0, (Chart.offset or 0) + step), nil
    self:Redraw()
end

-- Finds the selected record again in a changed view. If it is gone, the session that took its
-- place in the list is selected.
local function keepSelection(v)
    local e, q, sessions = H.selected, H.q, v.sessions
    local found = e and v.byRecord[e.record]
    -- The chart of one session shows all its runs, whichever fit the filter.
    if e and not found and q.session == e.session and v.position[e.session] then
        for _, x in ipairs(v.blocks[e.session]) do if x.record == e.record then found = x end end
    end
    if found then
        H.selected, H.position = found, v.position[found.session]
    elseif #sessions == 0 then
        H.selected, H.position, q.session = nil, nil, nil
    elseif e then
        H.position = math.min(H.position or 1, #sessions)
        H.selected, q.scope, q.session, Chart.offset = sessions[H.position], "sessions", nil, nil
    else
        -- The first one that fits: the tab stays the one being looked at.
        found = H.filter.kind and D.PickRun(v.entries, nil, q) or sessions[1]
        H.selected, H.position = found, v.position[found.session]
        q.scope, q.session, Chart.offset = found.kind == "run" and "runs" or "sessions", nil, nil
    end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function canDelete(e)
    return e ~= nil and e.kind == "session" and not e.current
end

local function removeSession(record)
    for _, char in pairs(ns.db.characters) do
        if type(char) == "table" then
            if char.current == record and char ~= ns.char then
                char.current = nil
                return true
            end
            local sessions = type(char.sessions) == "table" and char.sessions or {}
            for i = 1, #sessions do
                if sessions[i] == record then
                    table.remove(sessions, i)
                    return true
                end
            end
        end
    end
    return false
end

function H:DeleteRecord(record)
    if not record or record == (ns.Session and ns.Session:Current()) then return end
    if removeSession(record) then self:Refresh() end
end

function H:DeleteSelected()
    local e = self.selected
    if not canDelete(e) then return end
    local record = e.record
    if StaticPopup_Show and StaticPopupDialogs then
        StaticPopupDialogs.TACOSESH_DELETE_SESSION = {
            text = "Delete " .. (e.name and e.name:gsub("%%", "%%%%") .. "'s" or "this") .. " session" .. (e.name and D.Start(e) > 0 and " of " .. D.Day(e) or "")
                .. " and all its runs? This can't be undone.",
            button1 = "Delete",
            button2 = "Keep",
            OnAccept = function(_, data) H:DeleteRecord(data) end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopup_Show("TACOSESH_DELETE_SESSION", nil, nil, record)
    else
        self:DeleteRecord(record)
    end
end

-- `text` as lines of up to `width` bytes, broken at spaces: menus don't wrap.
local function wrapped(text, width)
    local lines, line = {}, nil
    for word in text:gmatch("%S+") do
        if line and #line + 1 + #word > width then
            lines[#lines + 1], line = line, nil
        end
        line = line and (line .. " " .. word) or word
    end
    lines[#lines + 1] = line
    return lines
end

-- The message as it would be posted, and where to.
function H:ShareMenu()
    local e = self.selected
    if not e then return end
    if not (MenuUtil and MenuUtil.CreateContextMenu) and not EasyMenu then
        ns.Print("Type /taco share to post it.")
        return
    end
    local message = ns.ShareMessage(e.record, e.kind == "run" and e.record.name or nil)
    local items = {}
    for _, text in ipairs(wrapped(message, 48)) do items[#items + 1] = { text = text, title = true } end
    for _, channel in ipairs(ns.ShareChannels()) do
        items[#items + 1] = { text = channel.text, func = function() ns.SendChat(message, channel.chatType) end }
    end
    W.Menu(self.shareButton, items, "TacoSeshHistoryMenu")
end

local function characterMenu(owner)
    local items = {}
    local list = D.Characters(ns.db.characters)
    if #list > 1 then
        items[1] = { text = "All characters", on = H.all, func = function() H:SetCharacter(F.ALL) end }
    end
    for _, c in ipairs(list) do
        items[#items + 1] = { text = H.ClassColor(c.class) .. c.title .. "|r  " .. grey(c.info), marked = false,
            on = not H.all and c.key == H:CharacterKey(), func = function() H:SetCharacter(c.key) end }
    end
    W.Menu(owner, items, "TacoSeshHistoryMenu")
end

local function sessionMenu(owner)
    local list, at = H:Sessions()
    local items = {}
    for i, e in ipairs(list) do
        items[i] = { text = D.MenuText(e, Theme:Hex(i == at and "text.menuActive" or "text.menuItem")), on = i == at, marked = false, func = function() H:PickSession(e.record) end }
    end
    W.Menu(owner, items, "TacoSeshHistoryMenu")
end

H.ClassColor = D.ClassColor

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------
local function makeHeader(f)
    local title = W.Text(f, "title", "text.title")
    W.Place(title, LEFT, 16, PICKER - LEFT - 6, 20)
    title:SetText("Taco Sesh History")
    local _, size = title:GetFont()
    H.title, H.titleBase, H.titleSize = title, size or 16, size or 16 -- the size the art's title gives way to

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -18, -14)
    close:SetScript("OnClick", function() f:Hide() end)
    H.close = close

    H.charButton = W.Dropdown(f, 200, characterMenu)
    H.charButton:SetPoint("TOPRIGHT", -48, -15)
end

-- Older, the session on display, newer. Older is on the left, as in the chart.
local function makePicker(f)
    local p = {}
    local function arrow(way, text, step)
        local b = W.Button(f, STEP_WIDTH, 22, text, "controls.dropdownFill", "controls.dropdownBorder", SMALL)
        b.label:SetWidth(STEP_WIDTH - 18)
        b.way = way
        b.triangle = W.Triangle(b, way, 4)
        b.triangle:SetPoint(way == "left" and "LEFT" or "RIGHT", way == "left" and 6 or -6, 0)
        b:SetScript("OnClick", function() H:StepSession(step) end)
        return b
    end
    p.older = arrow("left", "Older", 1)
    p.button = W.Dropdown(f, PICK_WIDTH, sessionMenu)
    p.label = p.button.label
    p.newer = arrow("right", "Newer", -1)
    H.picker = p
end

-- The selected record's number for a tab: text, and for loot the notable count.
local function tabValue(tab, e)
    local st = e.record.stats
    local top = tab == "rep" and Stats.TopRep(st)
    local n = top and top.net or D.Amount(st, tab)
    if n == 0 then return grey("none"), "", n end
    if tab == "loot" then
        local notable = #st.loot.notable
        if notable > 0 then return Format.Number(n), D.ACCENT .. notable .. " notable|r", n end
        return Format.Number(n) .. grey(n == 1 and " item" or " items"), "", n
    end
    local rate = Stats.PerHour(n, Stats.Active(e.record))
    if not rate then return Format.NONE, "", n end
    -- Six tabs leave room for one coin: "45g/hr", as in the runs list.
    local white = Theme:Code("text.value")
    local text = tab == "gold" and ((rate < 0 and D.RED or white) .. D.Short(tab, rate) .. "|r") or (rate < 0 and D.RED or white) .. Format.Short(math.floor(rate + 0.5)) .. "|r"
    return text .. grey("/hr"), "", n, rate
end

local function tabTip(b)
    local e = H.shown
    if not e then return nil end
    local _, _, n, rate = tabValue(b.tab, e)
    local top = b.tab == "rep" and Stats.TopRep(e.record.stats)
    local lines = { D.TEXT[b.tab].name }
    if top then lines[2] = top.name end
    if n == 0 then
        lines[#lines + 1] = "None in this " .. e.kind
    else
        if rate then lines[#lines + 1] = D.Full(b.tab, rate) .. "/hr" end
        lines[#lines + 1] = D.Signed(b.tab, n) .. " in total"
    end
    return lines
end

local function makeTabs(f)
    H.tabs = {}
    for i, tab in ipairs(D.TABS) do
        local b = CreateFrame("Button", nil, f)
        W.Place(b, LEFT + (i - 1) * (TAB_WIDTH + TAB_GAP), 46, TAB_WIDTH, 42)
        b.plain = { W.Box(b, "controls.tabFill", "controls.tabBorder", 3) } -- what the tab's art covers
        W.Highlight(b, "controls.tabHighlight", 1, 3)
        -- Lighter fill and an amber edge, drawn over the normal one.
        b.active = CreateFrame("Frame", nil, b)
        b.active:SetAllPoints()
        b.active.plain = { W.Box(b.active, "controls.tabActiveFill", "controls.tabActiveBorder", 3) }
        local over = CreateFrame("Frame", nil, b)
        over:SetAllPoints()
        b.over = over
        over:SetFrameLevel((b.active:GetFrameLevel() or 1) + 1)
        local icon = over:CreateTexture(nil, "ARTWORK")
        if W.Icon(tab) then Theme:Icon(icon, "chrome.icons." .. tab, "Interface\\Icons\\") else icon:SetTexture(iconPath(Format.PvPIcon())) end
        Theme:TexCoord(icon, "chrome.iconCrop")
        W.Place(icon, 7, 9, TAB_ICON, TAB_ICON)
        b.name = W.Text(over, SMALL, "text.label")
        W.Place(b.name, TAB_TEXT, 6, TAB_WIDTH - TAB_TEXT - 6, 13)
        b.name:SetText(D.TEXT[tab].name)
        b.value = W.Text(over, "medium")
        b.value:SetPoint("TOPLEFT", TAB_TEXT, -19)
        b.extra = W.Text(over, SMALL)
        b.extra:SetPoint("LEFT", b.value, "RIGHT", 4, 0)
        b.tab = tab
        W.Tooltip(b, tabTip)
        b:SetScript("OnClick", function() H:SetTab(tab) end)
        H.tabs[tab] = b
    end
end

local function makeFooter(f)
    local delete = CreateFrame("Button", nil, f)
    W.Place(delete, RIGHT, BOTTOM - 25, 120, 25)
    local label = W.Text(delete, TEXT, "controls.deleteText")
    label:SetPoint("LEFT")
    label:SetWidth(120)
    label:SetText("Delete session")
    delete.label, delete.plain = label, {} -- plain: nothing of its own to step aside for art
    if delete.SetMotionScriptsWhileDisabled then delete:SetMotionScriptsWhileDisabled(true) end
    W.Tooltip(delete, function(self)
        return not self:IsEnabled() and { "The session you are playing can't be deleted" } or nil
    end, function(self, isOver)
        if self.faced then return end -- art colors the label
        Theme:TextColor(label, isOver and self:IsEnabled() and "controls.deleteHover" or "controls.deleteText")
    end)
    delete:SetScript("OnClick", function() H:DeleteSelected() end)
    H.deleteButton = delete

    H.shareButton = W.Place(W.Action(f, 110, 25, "Share to chat", function() H:ShareMenu() end, TEXT), RIGHT + COLUMN - 110, BOTTOM - 25)
end

local function makeEmpty(f)
    local empty = CreateFrame("Frame", nil, f)
    empty:SetAllPoints()
    local title = W.Text(empty, "title", "text.title", "CENTER")
    title:SetPoint("TOP", 0, -190)
    title:SetWidth(700)
    title:SetText("No sessions for this character yet")
    local text = W.Text(empty, TEXT, "text.muted", "CENTER")
    text:SetPoint("TOP", 0, -220)
    text:SetWidth(700)
    text:SetWordWrap(true)
    text:SetText("Log in on them and play. A session starts by itself, and shows up here right away.")
    H.empty, H.emptyTitle = empty, title
end

function H:Create()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "TacoSeshHistory", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    W.window = f
    f:Hide()
    table.insert(UISpecialFrames, "TacoSeshHistory")

    -- Amber line, wood, board. A theme with art draws that over them, and they step aside.
    self.boardPlain = {}
    for i, layer in ipairs({ { "frame.boardEdge", 0 }, { "frame.boardWood", 1 }, { "frame.board", 6 } }) do
        local t = W.Solid(f, "BACKGROUND", layer[1], i - 8)
        t:SetPoint("TOPLEFT", layer[2], -layer[2])
        t:SetPoint("BOTTOMRIGHT", -layer[2], layer[2])
        self.boardPlain[i] = t
    end
    Theme:Backdrop(f, nil, nil, nil, "frame.historyArt")
    Theme:Skin(f, "window", "frame.historyArt", self.boardPlain)

    makeHeader(f)
    makeEmpty(f)
    local content = CreateFrame("Frame", nil, f)
    content:SetAllPoints()
    self.content = content
    makePicker(content)
    makeTabs(content)
    Chart:Create(content)
    Bar:Create(content)
    Details:Create(content)
    self.record, self.breakdown, self.runs = Details.record, Details.breakdown, Details.runs
    self.pages = Details.switch
    makeFooter(content)
    -- The chart's panel, where a theme with art draws its frame.
    local panel = CreateFrame("Frame", nil, content)
    W.Place(panel, 12, 85, 796, 209)
    self.chartPanel = panel
    Theme:Skin(content, "chart", "frame.chartArt", nil, panel)

    f:SetScript("OnShow", function() H:Refresh() end)
    self.frame = f
    self:LayoutWindow()
    return f
end

---------------------------------------------------------------------------
-- Layout by the theme's art
---------------------------------------------------------------------------
-- Sizes the window and places the header by the art (frame.historyArt), or as plain without
-- it. Done again only when something it depends on changed.
function H:LayoutWindow()
    local f = self.frame
    local art = Theme:ArtSpec("frame.historyArt")
    local shift, rise = art and number(art.shift, 0) or 0, art and number(art.rise, 0) or 0
    local title = art and type(art.title) == "table" and Theme.POINTS[art.title.point] and art.title or nil
    local close = art and type(art.close) == "table" and art.close or nil
    local size = art and type(art.title) == "table" and number(art.title.size, self.titleBase) or self.titleBase
    if size <= 0 then size = self.titleBase end
    local key = table.concat({ art and "art" or "plain", shift, rise, size, title and (title.point .. tostring(title.relPoint)
        .. number(title.x, 0) .. "," .. number(title.y, 0)) or "-", close and (number(close.x, -18) .. "," .. number(close.y, -14)
        .. "," .. number(close.size, 24)) or "-" }, "|")
    if key == self.layoutKey then return end
    self.layoutKey = key

    f:SetSize(WIDTH, HEIGHT + shift)
    for _, region in ipairs({ self.content, self.empty }) do
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", 0, -shift)
        region:SetPoint("BOTTOMRIGHT", 0, 0)
    end
    if f.SetClampRectInsets and rise ~= (self.rise or 0) then
        f:SetClampRectInsets(0, 0, rise, 0)
        f:SetHitRectInsets(0, 0, -rise, 0) -- what rises above the window drags it too
        self.rise = rise
    end

    local t = self.title
    if size ~= self.titleSize then
        Theme:FontSize(t, size)
        self.titleSize = size
    end
    if title then
        t:ClearAllPoints()
        t:SetPoint(title.point, f, Theme.POINTS[title.relPoint] and title.relPoint or title.point, number(title.x, 0), number(title.y, 0))
        t:SetSize(200, 20)
        t:SetJustifyH("CENTER")
    else
        W.Place(t, LEFT, 16, PICKER - LEFT - 6, 20)
        t:SetJustifyH("LEFT")
    end

    local c = self.close
    local s = close and number(close.size, 24) or 24
    c:SetSize(s, s)
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", close and number(close.x, -18) or -18, close and number(close.y, -14) or -14)

    local b = self.charButton
    b:ClearAllPoints()
    if art then b:SetPoint("TOPLEFT", LEFT, -15 - shift) else b:SetPoint("TOPRIGHT", -48, -15) end

    -- The picker steps right to make room for the character button.
    local x = art and PICKER + 34 or PICKER
    local p = self.picker
    W.Place(p.older, x, 15)
    W.Place(p.button, x + STEP_WIDTH + 4, 15)
    for _, step in ipairs({ p.older, p.newer }) do
        local inset = art and 8 or 5
        step.label:ClearAllPoints()
        step.label:SetPoint("CENTER", step.way == "left" and inset or -inset, 0)
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function drawCharacter()
    local key = H:CharacterKey()
    local b, text, name = H.charButton, "?", nil
    if H.all then text = "All characters" end
    for _, c in ipairs(H.all and {} or D.Characters(ns.db.characters)) do
        if c.key == key then
            name = H.ClassColor(c.class) .. c.title .. "|r"
            text = name .. (c.level and ("  " .. grey("Level " .. c.level)) or "")
        end
    end
    local width = W.Fit(b.label, text, 176) -- up to the picker
    b.full = nil
    if name and W.IsCut(b.label) then -- the name matters more than the level
        width, b.full = W.Fit(b.label, name, 176), text
    end
    b.wide = width + 32
    b:SetWidth(b.wide)
    W.Face(b, "controls.artDropdown", { b.triangle })
end

-- As wide as the header leaves beside the character button, and "Newer" right after it.
local function placePicker(p)
    local art = Theme:ArtSpec("frame.historyArt")
    local x = (art and PICKER + 34 or PICKER) + STEP_WIDTH + 4
    -- With art the character button is on the left, and the close button ends the row.
    local edge = art and WIDTH - 50 or WIDTH - 48 - (H.charButton.wide or 208) - 8
    local width = math.max(PICK_WIDTH, math.min(PICK_WIDEST, edge - x - 4 - STEP_WIDTH))
    p.button:SetWidth(width)
    W.Place(p.newer, x + width + 4, 15)
    return width - 28
end

-- A title that is too long is cut before anything else, keeping its count of runs; then the owner's
-- name; and if that isn't enough, "Session:" goes, then the weekday. The full text is on hover.
local function fitPicker(p, e, room)
    local name, title = e.short or e.name, D.Title(e)
    local base, count = title:match("^(.-)( x%d+)$")
    base, count = base or title, count or ""
    local shown = title
    local function set(owner)
        p.label:SetText(D.PickerText(e, owner, shown))
        return (p.label:GetStringWidth() or 0) <= room
    end
    if set(e.name) then return nil end
    local full, length = D.PickerText(e, e.name), 0
    for _ in base:gmatch("[^\128-\191]") do length = length + 1 end
    while length > 5 do
        base, length = base:gsub("[^\128-\191][\128-\191]*$", ""), length - 1
        shown = base:gsub("[%s%+,]+$", "") .. "..." .. count
        if set(e.name) then return full end
    end
    if e.name then W.FitName(p.label, function(owner) return D.PickerText(e, owner, shown) end, e.name, name, room) end
    p.label:SetWidth(0) -- a text with a width of its own measures no wider than that
    for _, drop in ipairs({ { "^Session: ", "" }, { "%a%a%a, (%a%a%a %d)", "%1" } }) do
        if (p.label:GetStringWidth() or 0) <= room then break end
        p.label:SetText((p.label:GetText():gsub(drop[1], drop[2], 1)))
    end
    return full
end

local function drawPicker()
    local list, at = H:Sessions()
    local p = H.picker
    local e = at and list[at]
    local room = placePicker(p)
    p.label:SetWidth(0)
    p.button.full = nil
    if e then
        p.button.full = fitPicker(p, e, room)
    else
        p.label:SetText(grey("No sessions here"))
    end
    p.label:SetWidth(room)
    W.Face(p.button, "controls.artDropdown", { p.button.triangle })
    for b, step in pairs({ [p.older] = 1, [p.newer] = -1 }) do
        local on = at ~= nil and list[at + step] ~= nil
        b:SetEnabled(on)
        b:SetAlpha(on and 1 or Theme:Number("controls.disabledAlpha", 1))
        W.Face(b, step == 1 and "controls.artStepLeft" or "controls.artStepRight", { b.triangle })
    end
end

local function drawTabs(e)
    local room = TAB_WIDTH - TAB_TEXT - 6
    for tab, b in pairs(H.tabs) do
        local text, extra = tabValue(tab, e)
        local active = H.q.tab == tab
        b.active:SetShown(active)
        local art = Theme:Skin(b, "face", "controls.artTab", b.plain)
        Theme:Skin(b.active, "face", "controls.artTabActive", b.active.plain)
        -- The art sits a little off the tab: its contents follow.
        local shift = art and type(art.shift) == "table" and art.shift or nil
        local x, y = shift and number(shift[1], 0) or 0, shift and number(shift[2], 0) or 0
        local at = x .. "," .. y
        if b.shiftAt ~= at then
            b.shiftAt = at
            b.over:ClearAllPoints()
            if x == 0 and y == 0 then
                b.over:SetAllPoints()
            else
                b.over:SetPoint("TOPLEFT", b, "TOPLEFT", x, y)
                b.over:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", x, y)
            end
        end
        Theme:TextColor(b.name, active and "text.labelActive" or "text.label")
        local used = W.Fit(b.value, text, room)
        b.extra:SetShown(extra ~= "" and room - used > 24)
        b.extra:SetText(extra)
        b.extra:SetWidth(math.max(1, room - used - 4))
    end
end

-- Looks at every record again and redraws.
function H:Refresh()
    self:Draw(self:View(true))
end

-- After a click: the records are the same, only what is shown of them changes.
function H:Redraw()
    self:Draw(self:View())
end

-- The once-a-second refresh: only the session being played changes by itself.
function H:Tick()
    local before = self.view
    local v = self:View()
    if v ~= before or v.live then self:Draw(v) end
end

local function drawFooter(e)
    local delete, can = H.deleteButton, canDelete(e)
    delete:SetShown(e ~= nil and e.kind == "session")
    delete:SetEnabled(can)
    -- With art the button is a face of its own, in place of the dimming and the left-hand label.
    local art = W.Face(delete, can and "controls.artButton" or "controls.artButtonOff")
    delete:SetAlpha((can or art) and 1 or Theme:Number("controls.disabledAlpha", 1))
    local at = art and "CENTER" or "LEFT"
    if delete.labelAt ~= at then
        delete.labelAt = at
        delete.label:ClearAllPoints()
        delete.label:SetPoint(at)
        delete.label:SetJustifyH(at)
    end
    H.shareButton:SetShown(e ~= nil)
    W.DrawAction(H.shareButton)
end

function H:Draw(v)
    keepSelection(v)
    if not self.frame then return end
    self:LayoutWindow()
    drawCharacter()
    local e, q = self.selected, self.q
    local open = self:IsOpen(v)
    local total = open and F.Totals(v) or nil
    -- Without any session at all it isn't the filter that hides them.
    local any = e ~= nil or (open and v.any == true)
    self.content:SetShown(any)
    self.empty:SetShown(not any)
    self.emptyTitle:SetText(self.all and "No sessions on any character yet" or "No sessions for this character yet")
    if not any then
        W.RefreshTooltip()
        return
    end

    local factions = q.tab == "rep" and F.Factions(v, total) or {}
    if q.tab == "rep" then
        local offered = {}
        for _, f in ipairs(factions) do offered[f.id] = true end
        if not offered[q.faction or 0] then
            -- The selected one's top faction, unless only the rest of its session earned that.
            local top = e and Stats.TopRep(e.record.stats)
            q.faction = top and offered[top.id] and top.id or factions[1] and factions[1].id
        end
    end

    local bars, count, earned = F.Pool(v, q)
    local peers = e and F.Peers(v, e, q)
    if self.reveal and e then Chart:Reveal(bars, e.record) end
    self.reveal = nil
    local onChart = e and e.kind == (q.scope == "runs" and "run" or "session")
    Chart:Draw({ bars = bars, total = count, earned = earned, q = q, selected = e, factions = factions, peers = onChart and peers or nil,
        open = open, all = self.all, part = self.all or F.Active(self.filter), reason = not e and F.EmptyReason(v, total) or nil,
        canClear = not e and F.Active(self.filter) })
    Bar:Draw(v, total, q)

    drawPicker()
    -- With nothing selected the tabs show the totals.
    self.shown = e or { kind = "range", record = { stats = total.stats, played = total.played, away = total.played - total.active } }
    drawTabs(self.shown)
    Details:Draw(e, q, e and v.own[e.char], e and v.blocks[e.session], peers, v, total)
    drawFooter(e)
    W.RefreshTooltip()
end

function H:Toggle()
    self:Create()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.filter, self.open = F.New(), false -- a filter lasts while the window is open
        Details.page = self.all and "totals" or nil
        self:View(true)
        self:SelectNewest()
        self.frame:Show()
    end
end

function H:OnLogin()
    ns:On("SESSION_CHANGED", function() if H.frame and H.frame:IsShown() then H:Refresh() end end)
    ns:On("RUN_CHANGED", function() if H.frame and H.frame:IsShown() then H:Refresh() end end)
    ns:On("THEME_CHANGED", function() if H.frame and H.frame:IsShown() then H:Refresh() end end)
    ns:On("SETTING_CHANGED", function(key)
        if key == "showAuctionValue" and H.frame and H.frame:IsShown() then H:Refresh() end
    end)
    if self.ticker then self.ticker:Cancel() end
    self.ticker = C_Timer.NewTicker(1, function()
        if H.frame and H.frame:IsShown() then H:Tick() end
    end)
end
