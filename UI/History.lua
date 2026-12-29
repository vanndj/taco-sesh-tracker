-- Taco Sesh Tracker: history window. The top row decides what is covered: a character, the days, an
-- activity. The "Showing" line under it names the one thing every number in the window is about: all of
-- that, one session or one run. The stat tabs, the chart and the three columns follow it.
--
-- This file holds what the window is set to and every move that changes it. HistoryBar draws the top row and
-- the line, HistoryChart the bars, HistoryDetails the columns; HistorySubject does the numbers and wording.
local _, ns = ...
local H = ns:NewModule("History")

local Stats, Format, D, W, Theme = ns.Stats, ns.Format, ns.HistoryData, ns.Widgets, ns.Theme
local F, S, Chart, Details, Bar = ns.HistoryFilter, ns.HistorySubject, ns.HistoryChart, ns.HistoryDetails, ns.HistoryBar

local WIDTH, HEIGHT = 820, 520
local LEFT, BOTTOM = 20, 504
local RIGHT, COLUMN = 533, 267 -- the right column, as in HistoryDetails
local TOP_ROW, TOP_RIGHT = 106, 770 -- where the top row starts after the title, and ends before the close button
local TAB_TOP, TAB_WIDTH, TAB_GAP, TAB_ICON, TAB_TEXT = 76, 125, 6, 24, 37 -- TAB_TEXT is where their text starts
local TITLE, FULL_TITLE = "Taco Sesh", "Taco Sesh History" -- the full one on the plate of a theme's art
local TEXT, SMALL = "body", "small"

local function iconPath(name) return "Interface\\Icons\\" .. name end

-- What the window is set to; see HistoryData. `scope`, `gold` and `faction` are worked out before each redraw.
H.q = { tab = "xp", faction = nil, perHour = true, scope = "sessions" }
H.chart, H.bar = Chart, Bar
H.filter, H.all = F.New(), false -- see HistoryFilter; `all`: every character
H.selected = nil -- the open session or run (an entry of HistoryData); nil: all that the top row covers
H.faction = nil -- the one picked, for as long as the window is open
H.runsChart = false -- whether the bars are runs while all is shown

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

-- The bars are always of the same kind as what is shown.
local function scopeOf(self)
    local e = self.selected
    local runs = self.filter.kind ~= nil or self.runsChart
    if e then runs = e.kind == "run" end
    return runs and "runs" or "sessions"
end

-- What the gold tab measures for bars of `scope`: the last choice, else farm value for runs and gold earned for sessions.
-- Auction prices give way to vendor prices where none were recorded; the choice is kept.
local GOLD_SETTING = { runs = "historyGoldRuns", sessions = "historyGoldSessions" }
local GOLD_DEFAULT = { runs = "farm", sessions = "gold" }
local function goldOf(v, scope)
    local choice = ns.db.settings[GOLD_SETTING[scope]]
    if choice == "gold" or choice == "farm" then return choice end
    if choice ~= "auction" then return GOLD_DEFAULT[scope] end
    for _, key in ipairs(S.GoldMeasures(v, scope)) do if key == choice then return choice end end
    return "farm"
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

-- The newest session. An empty one that has just begun is passed over when there is another.
function H:SelectNewest()
    local sessions = self:View().sessions
    self.selected = sessions[2] and justBegun(sessions[1]) and sessions[2] or sessions[1]
    self.q.tab, self.faction, self.runsChart = rememberedTab(self.selected), nil, false
    Chart.offset = nil
end

---------------------------------------------------------------------------
-- Moves. Only these change what the window is about; the tabs and switches change how it is shown.
---------------------------------------------------------------------------
-- All that the top row covers.
function H:GoRange()
    self.selected, self.runsChart, Chart.offset = nil, false, nil
    self:Redraw()
end

-- Changing the top row always shows all of what was picked.
local function setFilter(self, filter)
    self.filter = filter
    self:GoRange()
end

-- F.ALL for all characters. The days stay; the activity may be one the other never did.
function H:SetCharacter(key)
    self.all = key == F.ALL
    if not self.all then self.charKey = key end
    setFilter(self, { range = self.filter.range })
end

function H:SetRange(range)
    setFilter(self, { range = range, kind = self.filter.kind, place = self.filter.place })
end

-- A type of run, one place of it, or neither for everything.
function H:SetWhat(kind, place)
    setFilter(self, { range = self.filter.range, back = self.filter.back, kind = kind, place = place })
end

function H:ClearFilter()
    setFilter(self, F.New())
end

function H:SelectEntry(e)
    if not e then return nil end
    self.selected, self.reveal = e, true
    if scopeOf(self) ~= self.q.scope then Chart.offset = nil end
    self:Redraw()
    return e
end

function H:Select(index)
    return self:SelectEntry(self:Entries()[index])
end

-- The session of the open run, also when an activity leaves whole sessions out.
function H:OpenSession()
    local e = self.selected
    if not e then return end
    if self.filter.kind then self.filter = { range = self.filter.range, back = self.filter.back } end
    return self:SelectEntry(self:View().byRecord[e.session])
end

-- Where Older (1) or Newer (-1) goes: the entry or the filter, or nil; and the lines of its tooltip.
local function stepTarget(self, way)
    local v, e, filter = self:View(), self.selected, self.filter
    local word = way > 0 and "Older" or "Newer"
    if e then
        local x = S.Next(v, e, way)
        if x then return x, { word .. " " .. e.kind, D.When(x) .. ", " .. D.Title(x) } end
        return nil, { "This is the " .. (way > 0 and "oldest " or "newest ") .. e.kind .. " here" }
    end
    if filter.range == "all" then
        return nil, { "Older and Newer", "Pick Today, 7 days or 30 days to go back", "a day, a week or a month at a time." }
    end
    local back = (filter.back or 0) + way
    if back < 0 then return nil, { "This is the newest" } end
    if v.cache.older == nil then v.cache.older = F.HasOlder(v) end
    if way > 0 and not v.cache.older then return nil, { "Nothing older" } end
    local to = { range = filter.range, back = back > 0 and back or nil, kind = filter.kind, place = filter.place }
    local length = ({ today = "One day", week = "7 days", month = "30 days" })[filter.range]
    return to, { length .. (way > 0 and " back" or " on"), F.RangeText(to) }
end

function H:StepInfo(way)
    local to, tip = stepTarget(self, way)
    return to ~= nil, tip
end

-- To the next older (1) or newer (-1) one of what is shown: a session, a run or a period.
function H:Step(way)
    local to = stepTarget(self, way)
    if not to then return end
    if self.selected then return self:SelectEntry(to) end
    self.filter, Chart.offset = to, nil -- the bars stay what they are
    self:Redraw()
end

-- Whether the bars can be sessions, or runs, and otherwise why not.
function H:ScopeInfo(scope)
    local e, filter = self.selected, self.filter
    if scope == "sessions" and filter.kind then
        return false, { "Sessions", F.WhatText(filter) .. " covers runs, not whole sessions.", "Pick Everything to see sessions." }
    end
    if scope == "runs" and e and e.kind == "session" and #self:View().blocks[e.record] < 2 then
        return false, { "Runs", "This session has no runs." }
    end
    return true
end

-- With a session or run open this moves down to its first run with the stat, or up to its session.
function H:SetScope(scope)
    local e = self.selected
    if scope == self.q.scope or not self:ScopeInfo(scope) then return end
    if not e then
        self.runsChart, Chart.offset = scope == "runs", nil
        return self:Redraw()
    end
    if scope == "sessions" then return self:OpenSession() end
    local block = self:View().blocks[e.record]
    local target = block[2]
    local q = { tab = self.q.tab, gold = goldOf(self:View(), "runs"), faction = self.q.faction }
    for i = #block, 2, -1 do
        if D.Has(block[i].record, q) then target = block[i] end
    end
    self:SelectEntry(target)
end

---------------------------------------------------------------------------
-- How it is shown
---------------------------------------------------------------------------
function H:SetTab(tab)
    if tab == self.q.tab then return end
    self.q.tab, ns.db.settings.historyTab = tab, tab
    Chart.offset = nil
    self:Redraw()
end

-- "gold", "farm" or "auction", for the kind of bars that is open: sessions and runs each keep their own.
function H:SetGold(key)
    ns.db.settings[GOLD_SETTING[self.q.scope]] = key
    Chart.offset = nil
    self:Redraw()
end

function H:SetFaction(id)
    self.faction, Chart.offset = id, nil
    self:Redraw()
end

function H:SetPerHour(perHour)
    self.q.perHour = perHour
    self.reveal = true
    self:Redraw()
end

-- Positive steps go to older ones.
function H:ScrollChart(step)
    Chart.offset, Chart.anchor = math.max(0, (Chart.offset or 0) + step), nil
    self:Redraw()
end

-- Finds the open record again in a changed view. The session that took its place in the list is opened when a
-- session is gone; a run that no longer fits gives way to all of them.
local function keepSelection(v)
    local e = H.selected
    if not e then return end
    local found = v.byRecord[e.record]
    if found and (found.kind == "run" or not H.filter.kind) then
        H.selected, H.position = found, v.position[found.session]
        return
    end
    Chart.offset = nil
    H.selected = e.kind == "session" and not H.filter.kind and v.sessions[math.min(H.position or 1, #v.sessions)] or nil
    H.position = H.selected and v.position[H.selected.record]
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

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------
local function makeHeader(f)
    local title = W.Text(f, "title", "text.title")
    W.Place(title, LEFT, 16, TOP_ROW - LEFT - 4, 20)
    title:SetText(TITLE)
    local _, size = title:GetFont()
    H.title, H.titleBase, H.titleSize = title, size or 16, size or 16 -- the size the art's title gives way to

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -18, -14)
    close:SetScript("OnClick", function() f:Hide() end)
    H.close = close
end

local function makeTabs(f)
    H.tabs = {}
    for i, tab in ipairs(D.TABS) do
        local b = CreateFrame("Button", nil, f)
        W.Place(b, LEFT + (i - 1) * (TAB_WIDTH + TAB_GAP), TAB_TOP, TAB_WIDTH, 42)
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
        W.Tooltip(b, function(self) return self.lines end)
        b:SetScript("OnClick", function() H:SetTab(tab) end)
        H.tabs[tab] = b
    end
end

local function makeFooter(f)
    local delete = CreateFrame("Button", nil, f)
    W.Place(delete, RIGHT, BOTTOM - 25, 120, 25)
    local label = W.Text(delete, TEXT, "controls.deleteText")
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

    H.shareButton = W.Place(W.Action(f, 76, 25, "Share...", function() H:ShareMenu() end, TEXT), RIGHT + COLUMN - 76, BOTTOM - 25)
    W.Tooltip(H.shareButton, function() return { "Share...", "Shows the message and asks where to post it." } end)

    H.sessionButton = W.Place(W.Action(f, 120, 25, "Its whole session", function() H:OpenSession() end), LEFT, BOTTOM - 25)
    W.Tooltip(H.sessionButton, function()
        local e = H.selected
        if not e then return nil end
        local session = { kind = "session", record = e.session, session = e.session }
        return { "Open the session this run was in", D.When(session) .. ", " .. D.Title(session), "The activity goes back to Everything." }
    end)
end

local function centered(parent, font, color, y)
    local fs = W.Text(parent, font, color, "CENTER")
    fs:SetPoint("TOP", 0, -y)
    fs:SetWidth(700)
    return fs
end

-- For a character without any history, and for when nothing fits the top row: that one offers wider choices.
local function makeEmpty(f, content)
    local empty = CreateFrame("Frame", nil, f)
    empty:SetAllPoints()
    H.empty, H.emptyTitle = empty, centered(empty, "title", "text.title", 190)
    local text = centered(empty, TEXT, "text.muted", 220)
    text:SetWordWrap(true)
    text:SetText("Log in on them and play. A session starts by itself, and shows up here right away.")

    local nothing = CreateFrame("Frame", nil, content)
    nothing:SetAllPoints()
    H.nothing, H.nothingTitle = nothing, centered(nothing, "medium", "text.title", 180)
    H.nothingTitle:SetWordWrap(true)
    H.nothingHint = centered(nothing, TEXT, "text.muted", 218)
    H.nothingHint:SetText("The top row decides what is shown. Widen it:")
    H.wider = {}
    for i = 1, 3 do
        local b = W.Action(nothing, 120, 24, "", nil, TEXT)
        b:SetScript("OnClick", function() setFilter(H, b.filter) end)
        H.wider[i] = b
    end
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
    local top, content = CreateFrame("Frame", nil, f), CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    content:SetAllPoints()
    self.top, self.content = top, content
    makeEmpty(f, content)
    Bar:CreateTop(top)
    Bar:CreateLine(content)
    makeTabs(content)
    -- All that is about records, and gone when nothing fits.
    local body = CreateFrame("Frame", nil, content)
    body:SetAllPoints()
    self.body = body
    Chart:Create(body)
    Details:Create(body)
    self.record, self.breakdown, self.runs = Details.record, Details.breakdown, Details.runs
    self.pages = Details.switch
    makeFooter(body)
    -- The chart's panel, where a theme with art draws its frame.
    local panel = CreateFrame("Frame", nil, body)
    W.Place(panel, 12, 119, 796, 176)
    self.chartPanel = panel
    Theme:Skin(body, "chart", "frame.chartArt", nil, panel)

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
    for _, region in ipairs({ self.top, self.content, self.empty }) do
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
    t:SetText(art and FULL_TITLE or TITLE)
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
        W.Place(t, LEFT, 16, art and 200 or TOP_ROW - LEFT - 4, 20)
        t:SetJustifyH("LEFT")
    end

    local c = self.close
    local s = close and number(close.size, 24) or 24
    c:SetSize(s, s)
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", close and number(close.x, -18) or -18, close and number(close.y, -14) or -14)

    self.topLeft, self.topRight = art and LEFT or TOP_ROW, art and TOP_RIGHT - 6 or TOP_RIGHT
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function drawTabs(sub)
    local room = TAB_WIDTH - TAB_TEXT - 6
    for tab, b in pairs(H.tabs) do
        local text, extra, lines = S.TabText(sub, H.q, tab, H.q.faction)
        b.lines = lines
        if tab == "gold" then b.name:SetText(D.TEXT[H.q.gold].short or D.TEXT[H.q.gold].name) end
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
        -- The note is shown whole or not at all: a wide font leaves it to the tooltip.
        b.extra:SetShown(extra ~= "" and used + 4 + W.Fit(b.extra, extra, TAB_WIDTH) <= room)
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
    -- The label is only as wide as its text, so where it is anchored is where it shows: the game can keep
    -- drawing a text with the alignment it was set with.
    local at = art and "CENTER" or "LEFT"
    delete.label:ClearAllPoints()
    delete.label:SetPoint(at)
    delete.label:SetJustifyH(at)
    W.Fit(delete.label, "Delete session", 120)
    H.shareButton:SetShown(e ~= nil)
    W.DrawAction(H.shareButton)
    -- Without an activity the line has a way back to it.
    H.sessionButton:SetShown(e ~= nil and e.kind == "run" and H.filter.kind ~= nil)
    W.DrawAction(H.sessionButton)
end

local function drawNothing(v, total)
    H.nothingTitle:SetText(F.EmptyReason(v, total))
    local choices = S.Wider(v)
    H.nothingHint:SetShown(#choices > 0)
    local x = 0
    for i, b in ipairs(H.wider) do
        local choice = choices[i]
        b:SetShown(choice ~= nil)
        if choice then
            b.filter = choice.filter
            local width = W.Fit(b.label, choice.text, 340) + 22
            W.Place(b, x, 240, width, 24)
            W.DrawAction(b)
            x = x + width + 8
        end
    end
    local shift = (WIDTH - x + 8) / 2
    for i = 1, math.min(#choices, #H.wider) do
        local b = H.wider[i]
        local _, _, _, at = b:GetPoint(1)
        W.Place(b, at + shift, 240)
    end
end

function H:Draw(v)
    keepSelection(v)
    if not self.frame then return end
    self:LayoutWindow()
    local e, q = self.selected, self.q
    q.scope = scopeOf(self)
    local any = v.any == true
    self.content:SetShown(any)
    self.empty:SetShown(not any)
    self.emptyTitle:SetText(self.all and "No sessions on any character yet" or "No sessions for this character yet")
    Bar:DrawTop(v, any, self.topLeft, self.topRight)
    if not any then
        W.RefreshTooltip()
        return
    end

    local sub = S.Of(v, e)
    self.sub = sub
    q.gold = goldOf(v, q.scope)
    local factions = q.tab == "rep" and F.Factions(v) or {}
    q.faction = S.Faction(sub, { tab = q.tab, faction = self.faction }, factions)
    Bar:DrawLine(sub, q)
    drawTabs(sub)

    -- Archived sessions have totals but no bars.
    local none = e == nil and #(v.unit == "run" and v.runs or v.sessions) == 0 and sub.total.sessions == 0
    self.body:SetShown(not none)
    self.nothing:SetShown(none)
    if none then
        drawNothing(v, sub.total)
        W.RefreshTooltip()
        return
    end
    local bars = F.Pool(v, q)
    if self.reveal and e then Chart:Reveal(bars, e.record) end
    self.reveal = nil
    Chart:Draw({ sub = sub, q = q, bars = bars, factions = factions })
    Details:Draw(sub, q, e and F.Peers(v, e, q) or nil)
    drawFooter(e)
    W.RefreshTooltip()
end

function H:Toggle()
    self:Create()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.filter = F.New() -- a filter lasts while the window is open
        Details.page, Details.runPage = "breakdown", "breakdown"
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
