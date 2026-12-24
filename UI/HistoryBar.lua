-- Taco Sesh Tracker: the top two rows of the history window. The top row says what is covered
-- (character, days, activity); the "Showing" line under it names the one thing every number is about.
-- That is the first and only thing after the word, boxed; the ways back are at the line's right end.
local _, ns = ...
local B = {}
ns.HistoryBar = B

local D, F, W, Theme, Format = ns.HistoryData, ns.HistoryFilter, ns.Widgets, ns.Theme, ns.Format

local MENU = "TacoSeshHistoryMenu"
local GAP, CHARACTER, RANGE, WHAT, ARROW = 6, 194, 136, 170, 30 -- the widest each dropdown gets, its arrow included
local LINE_X, LINE_Y, LINE_WIDTH, LINE_HEIGHT = 20, 43, 780, 28
local FIRST, LIMIT = 62, LINE_WIDTH - 140 -- where what is shown starts at the earliest, and where the line ends before Older and Newer
local WORD_X = 9 -- "Showing"
local RANGE_MAX, PICK = 400, 20 -- the widest all of it gets, and the arrow part
local PICK_GAP, BACK_GAP, CLEAR, BACK_MAX = 8, 6, 12, 160 -- before "Pick a ...", between the ways back, before them
local PAD = 16 -- around a button's label

local function grey(text) return D.GREY .. text .. "|r" end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------
local function characterMenu(owner)
    local H = ns.History
    local items = {}
    local list = D.Characters(ns.db.characters)
    if #list > 1 then
        items[1] = { text = "All characters", on = H.all, func = function() ns.History:SetCharacter(F.ALL) end }
    end
    for _, c in ipairs(list) do
        items[#items + 1] = { text = D.ClassColor(c.class) .. c.title .. "|r  " .. grey(c.info), marked = false,
            on = not H.all and c.key == H:CharacterKey(), func = function() ns.History:SetCharacter(c.key) end }
    end
    W.Menu(owner, items, MENU)
end

local function rangeMenu(owner)
    local items = {}
    local filter = B.view.filter
    for i, range in ipairs(F.RANGES) do
        -- An earlier week is none of these.
        items[i] = { text = range.text, on = filter.range == range.key and (filter.back or 0) == 0,
            func = function() ns.History:SetRange(range.key) end }
    end
    W.Menu(owner, items, MENU)
end

local function whatMenu(owner)
    local filter = B.view.filter
    local items = { { text = "Everything", on = filter.kind == nil, func = function() ns.History:SetWhat() end } }
    for _, group in ipairs(F.Places(ns.History:View())) do
        local kind = group.kind.key
        items[#items + 1] = { text = group.kind.title, title = true }
        items[#items + 1] = { text = group.kind.all, on = filter.kind == kind and not filter.place, func = function() ns.History:SetWhat(kind) end }
        for _, x in ipairs(group.places) do
            items[#items + 1] = { text = x.text, on = filter.place ~= nil and D.SamePlace(filter.place, x.place),
                func = function() ns.History:SetWhat(kind, x.place) end }
        end
    end
    W.Menu(owner, items, MENU)
end

local function sessionMenu(owner)
    local open = B.session and B.session.record
    local items = {}
    for i, e in ipairs(B.view.sessions) do
        local on = e.record == open
        items[i] = { text = D.MenuText(e, Theme:Hex(on and "text.menuActive" or "text.menuItem")), on = on, marked = false,
            func = function() ns.History:SelectEntry(e) end }
    end
    W.Menu(owner, items, MENU)
end

-- Runs under a title for each day, so a row only needs the time.
local function runMenu(owner)
    local open = B.sub.record
    local items, last = {}, nil
    for _, e in ipairs(B.view.runs) do
        local day = D.DayText(e)
        if day ~= last then
            items[#items + 1] = { text = day, title = true }
            last = day
        end
        local on = e.record == open
        local clock = D.When(e):sub(#day + 2)
        items[#items + 1] = { text = (e.who and e.who .. "  " or "") .. (clock ~= "" and grey(clock) .. "  " or "")
            .. "|cff" .. Theme:Hex(on and "text.menuActive" or "text.menuItem") .. D.Title(e) .. "|r  "
            .. grey(Format.Duration(e.record.played) .. D.ResultText(e)), on = on, marked = false,
            func = function() ns.History:SelectEntry(e) end }
    end
    W.Menu(owner, items, MENU)
end

---------------------------------------------------------------------------
-- The top row
---------------------------------------------------------------------------
-- The tooltip of a dropdown: what it picks, and the whole label when that was cut.
local function dropdownTip(b, title, text)
    W.Tooltip(b, function(self)
        local lines = { title, text }
        local full = self.full or W.IsCut(self.label) and self.label:GetText()
        if full then lines[#lines + 1] = full end
        return lines
    end)
end

function B:CreateTop(f)
    self.character = W.Dropdown(f, CHARACTER, characterMenu)
    dropdownTip(self.character, "Character")
    self.range = W.Dropdown(f, RANGE, rangeMenu)
    dropdownTip(self.range, "Days", "A session counts on the day it started.")
    self.what = W.Dropdown(f, WHAT, whatMenu)
    dropdownTip(self.what, "What you did", "Everything, a type of run, or one place.")
    self.clear = W.Action(f, 84, 20, "Clear filter", function() ns.History:ClearFilter() end)
    W.Tooltip(self.clear, function() return { "Clear filter", "Back to all time and everything." } end)
    self.export = W.Action(f, 54, 20, "Export", function() ns.ExportBox:Open() end)
    W.Tooltip(self.export, function()
        return { "Export", "Copy everything the top row covers,", "as a table for a spreadsheet or as text." }
    end)
end

local function placeDropdown(b, width, x)
    W.Place(b, x, 15, width + ARROW, 22)
    W.Face(b, "controls.artDropdown", { b.triangle })
    return x + width + ARROW + GAP
end

local function drawCharacter(x)
    local H, b = ns.History, B.character
    local text, name = H.all and "All characters" or "?", nil
    if not H.all then
        local key = H:CharacterKey()
        for _, c in ipairs(D.Characters(ns.db.characters)) do
            if c.key == key then
                name = D.ClassColor(c.class) .. c.title .. "|r"
                text = name .. (c.level and ("  " .. grey("Level " .. c.level)) or "")
            end
        end
    end
    local width = W.Fit(b.label, text, CHARACTER - ARROW)
    b.full = nil
    if name and W.IsCut(b.label) then -- the name matters more than the level
        width, b.full = W.Fit(b.label, name, CHARACTER - ARROW), text
    end
    return placeDropdown(b, width, x)
end

-- `any` is false for a character without any history: there is nothing to narrow down or export.
function B:DrawTop(v, any, x, right)
    self.view = v
    x = drawCharacter(x)
    any = any and true or false
    self.range:SetShown(any)
    self.what:SetShown(any)
    self.export:SetShown(any)
    self.clear:SetShown(any and F.Active(v.filter))
    if not any then return end
    x = placeDropdown(self.range, W.Fit(self.range.label, F.RangeText(v.filter), RANGE - ARROW), x)
    x = placeDropdown(self.what, W.Fit(self.what.label, F.WhatText(v.filter), WHAT - ARROW), x)
    W.Place(self.clear, x, 16)
    W.DrawAction(self.clear)
    W.Place(self.export, right - 54, 16)
    W.DrawAction(self.export)
end

---------------------------------------------------------------------------
-- The "Showing" line
---------------------------------------------------------------------------
-- A part of what is shown: a boxed button.
local function part(line, onClick)
    local b = CreateFrame("Button", nil, line)
    b.fill, b.border = W.Box(b, "controls.tabActiveFill", "controls.tabActiveBorder")
    if onClick then W.Highlight(b, "controls.highlight", 1) end -- without a menu it leads nowhere
    b:SetScript("OnClick", onClick)
    b:Hide()
    return b
end

-- What is shown: its name, and for a session or run an arrow to pick another. Both open `menu`.
local function shownPart(line, menu, tip)
    local b = part(line, menu)
    b.label = W.Text(b, "body", "text.value")
    b.label:SetPoint("LEFT", 8, 0)
    W.Tooltip(b, function(self)
        local lines = tip()
        if self.full then lines[#lines + 1] = self.full end
        return lines
    end)
    if not menu then return b end
    b.pick = part(line, menu)
    b.pick.triangle = W.Triangle(b.pick, "down", 4)
    b.pick.triangle:SetPoint("CENTER")
    W.Tooltip(b.pick, function() return { "Pick another" } end)
    return b
end

local function sessionTip()
    local e = B.session
    return { D.When(e), D.Title(e) .. ", " .. Format.Duration(e.record.played) }
end

local function runTip()
    local e = B.sub.entry
    return { D.Title(e), D.When(e) .. ", " .. Format.Duration(e.record.played) .. D.ResultText(e) }
end

local function rangeTip()
    if B.count == 1 then return { "Everything below is about this " .. B.view.unit .. "." } end
    return { "Everything below is about these " .. ns.HistorySubject.Plural(B.count, B.view.unit) .. "." }
end

-- A way back: a quiet button toward the right end of the line. `full` is its label when that was shortened.
local function backButton(line, onClick, tip)
    local b = W.Button(line, 80, 20, "", "controls.dropdownFill", "controls.dropdownBorder", "small")
    Theme:TextColor(b.label, "text.label")
    b:SetScript("OnClick", onClick)
    W.Tooltip(b, function(self)
        local lines = tip()
        if self.full then lines[#lines + 1] = self.full end
        return lines
    end)
    b:Hide()
    return b
end

local function backSessionTip()
    local e = B.session
    return { "Back to the whole session", D.Title(e) .. ", " .. Format.Duration(e.record.played) }
end

local function backRangeTip()
    local n, unit = B.count, B.view.filter.kind and "run" or "session"
    return { "Back to " .. (n == 1 and "" or "all ") .. ns.HistorySubject.Plural(n, unit) }
end

-- Older (way 1) or Newer (-1): they stay at the right end, so they can be clicked again and again.
local function stepper(line, way, text, x, textX, arrow, arrowX)
    local b = W.Button(line, 60, 20, text, "controls.dropdownFill", "controls.dropdownBorder", "small")
    W.Place(b, x, 3)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", textX, 0)
    b.label:SetWidth(42)
    b.triangle = W.Triangle(b, arrow, 4)
    b.triangle:SetPoint("LEFT", arrowX, 0)
    b:SetScript("OnClick", function() ns.History:Step(way) end)
    -- The tooltip of a greyed one says why.
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    W.Tooltip(b, function()
        local _, lines = ns.History:StepInfo(way)
        return lines
    end)
    return b
end

function B:CreateLine(content)
    local line = CreateFrame("Frame", nil, content)
    W.Place(line, LINE_X, LINE_Y, LINE_WIDTH, LINE_HEIGHT)
    W.Box(line, "controls.tabFill", "controls.tabBorder")
    self.line = line

    local showing = W.Text(line, "body", "text.muted")
    W.Place(showing, WORD_X, 0, FIRST - WORD_X - 3, 26)
    self.showing, self.first = showing, FIRST

    self.steps = {
        range = shownPart(line, nil, rangeTip),
        session = shownPart(line, sessionMenu, sessionTip),
        run = shownPart(line, runMenu, runTip),
    }
    self.back = {
        session = backButton(line, function() ns.History:SelectEntry(B.session) end, backSessionTip),
        range = backButton(line, function() ns.History:GoRange() end, backRangeTip),
    }

    local pick = W.Button(line, 100, 22, "", "controls.dropdownFill", "controls.dropdownBorder")
    Theme:TextColor(pick.label, "text.label")
    pick.label:SetJustifyH("LEFT")
    pick.label:ClearAllPoints()
    pick.label:SetPoint("LEFT", 8, 0)
    pick.triangle = W.Triangle(pick, "down", 4)
    pick.triangle:SetPoint("RIGHT", -8, 0)
    pick:SetScript("OnClick", function(self)
        if B.view.unit == "run" then runMenu(self) else sessionMenu(self) end
    end)
    W.Tooltip(pick, function() return { "Or click a bar in the chart" } end)
    self.pick = pick

    self.older = stepper(line, 1, "Older", LINE_WIDTH - 126, 14, "left", 6)
    self.newer = stepper(line, -1, "Newer", LINE_WIDTH - 64, 2, "right", 49)
end

-- Shows what the line names, right after "Showing", at most `room` wide, and returns where it ends.
-- `owner`: the entry whose name comes first, shortened before the rest is cut.
local function drawShown(b, room, text, owner)
    local label, max = b.label, math.max(1, room - PAD)
    local full = owner and D.Who(owner) .. " " .. text or text
    label:SetWidth(0)
    label:SetText(full)
    local width = math.ceil(label:GetStringWidth() or 0) + 2
    b.full = nil
    if width <= max then
        label:SetWidth(width)
    else
        width, b.full = max, full
        if owner then
            W.FitName(label, function(name) return D.Who(owner, name) .. " " .. text end, owner.name, owner.short or owner.name, max)
        else
            label:SetWidth(max)
        end
    end
    W.Place(b, B.first, 2, width + PAD, 22)
    b:Show()
    local stop = B.first + width + PAD
    if b.pick then
        W.Place(b.pick, stop - 1, 2, PICK, 22) -- the two share a border
        b.pick:Show()
        stop = stop - 1 + PICK
    end
    return stop
end

-- Puts a way back so that it ends at `stop`, and returns where it starts. `target` names where it goes, and
-- is what is left of "Back to ..." when that is too wide.
local function drawBack(b, stop, target)
    local text = "Back to " .. target
    local width = W.Fit(b.label, text, LINE_WIDTH)
    b.full = nil
    if width > BACK_MAX - PAD then
        b.full = text
        width = W.Fit(b.label, target:gsub("^%l", string.upper), BACK_MAX - PAD)
    end
    W.Place(b, stop - width - PAD, 3, width + PAD, 20)
    b:Show()
    return stop - width - PAD
end

-- "Back to all time", "Back to yesterday", "Back to Dec 9 - 15": the days the top row has.
local function backDays(filter)
    return (F.RangeText(filter):gsub("^All", "all"):gsub("^Today", "today"):gsub("^Yesterday", "yesterday"))
end

local function drawStepper(b, way, art)
    local on = ns.History:StepInfo(way) and true or false
    b:SetEnabled(on)
    b:SetAlpha(on and 1 or Theme:Number("controls.disabledAlpha", 1))
    W.Face(b, art, { b.triangle })
end

function B:DrawLine(sub, q)
    local S, v = ns.HistorySubject, sub.view
    self.sub, self.view, self.q = sub, v, q
    -- What is shown starts after the word, however wide the font draws that.
    self.first = math.max(FIRST, WORD_X + W.Fit(self.showing, "Showing", LINE_WIDTH) + 3)
    local steps, back, filter = self.steps, self.back, v.filter
    local kind = sub.kind

    -- How many the range holds, archived sessions included.
    local count = kind == "range" and sub.count or F.Count(v)
    self.count = count

    local session
    if kind == "session" then
        session = sub.entry
    elseif kind == "run" and not filter.kind then
        session = v.byRecord[sub.entry.session]
    end
    self.session = session

    -- Only the ones not used: hiding a button for a moment closes its tooltip and loses a click on it.
    for key, b in pairs(steps) do
        if key ~= kind then
            b:Hide()
            if b.pick then b.pick:Hide() end
        end
    end
    if kind == "range" then back.range:Hide() end
    if not (kind == "run" and session) then back.session:Hide() end

    -- A button to pick one, after all of them, when there is one to pick.
    local pick = self.pick
    local records = v.unit == "run" and v.runs or v.sessions
    local pickWidth = 0
    if kind == "range" and #records > 0 then
        pickWidth = W.Fit(pick.label, v.unit == "run" and "Pick a run" or "Pick a session", 150) + ARROW
    end
    pick:SetShown(pickWidth > 0)

    if kind == "range" then
        local room = pickWidth > 0 and math.min(RANGE_MAX, LIMIT - self.first - PICK_GAP - pickWidth) or RANGE_MAX
        local amount = count == 0 and "no " .. v.unit .. "s" or S.Plural(count, v.unit)
        local stop = drawShown(steps.range, room, S.RangeName(filter) .. " (" .. amount .. ")")
        if pickWidth > 0 then W.Place(pick, stop + PICK_GAP, 2, pickWidth, 22) end
    else
        -- The ways back first: the name gets all the room they leave.
        local x = drawBack(back.range, LIMIT, backDays(filter))
        if kind == "run" and session then x = drawBack(back.session, x - BACK_GAP, "session") end
        local e = sub.entry
        local text, owner = D.WhenInside(e) .. ", " .. D.Title(e) .. ", " .. Format.Duration(e.record.played), nil
        if kind == "run" then text = text .. D.ResultText(e) end
        if e.name then owner = e end
        drawShown(steps[kind], x - CLEAR - self.first - (PICK - 1), text, owner)
    end

    drawStepper(self.older, 1, "controls.artStepLeft")
    drawStepper(self.newer, -1, "controls.artStepRight")
end
