-- Taco Sesh Tracker: the top two rows of the history window. The top row says what is covered
-- (character, days, activity); the "Showing" line under it names the one thing every number is about.
-- The steps of the line go from all of it down to a session or run, and the last one is lit.
local _, ns = ...
local B = {}
ns.HistoryBar = B

local D, F, W, Theme, Format = ns.HistoryData, ns.HistoryFilter, ns.Widgets, ns.Theme, ns.Format

local MENU = "TacoSeshHistoryMenu"
local GAP, CHARACTER, RANGE, WHAT, ARROW = 6, 194, 136, 170, 30 -- the widest each dropdown gets, its arrow included
local LINE_X, LINE_Y, LINE_WIDTH, LINE_HEIGHT = 20, 43, 780, 28
local FIRST, LIMIT = 62, LINE_WIDTH - 132 -- where the steps start, and end before Older and Newer
local RANGE_MAX, SEPARATOR, PICK = 400, 14, 20 -- the widest the first step gets, the room between two, the arrow part
local PAD = 16 -- around a step's label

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
    self.clear = W.Action(f, 66, 20, "Clear filter", function() ns.History:ClearFilter() end)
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
-- A part of the line: a button that is boxed while it is lit.
local function part(line, onClick)
    local b = CreateFrame("Button", nil, line)
    b.fill, b.border = W.Box(b, "controls.tabActiveFill", "controls.tabActiveBorder")
    b.hover = W.Highlight(b, "controls.highlight", 1)
    b:SetScript("OnClick", onClick)
    b:Hide()
    return b
end

local function light(b, lit)
    b.fill:SetShown(lit)
    b.border:SetShown(lit)
end

local function stepButton(line, onClick, tip)
    local b = part(line, onClick)
    b.label = W.Text(b, "body")
    b.label:SetPoint("LEFT", 8, 0)
    W.Tooltip(b, function(self)
        local lines = tip()
        if self.full then lines[#lines + 1] = self.full end
        return lines
    end)
    return b
end

local function arrowPart(line, menu)
    local b = part(line, menu)
    b.triangle = W.Triangle(b, "down", 4)
    b.triangle:SetPoint("CENTER")
    W.Tooltip(b, function() return { "Pick another" } end)
    return b
end

local function sessionTip()
    local e = B.session
    local name = D.Title(e) .. ", " .. Format.Duration(e.record.played)
    if B.sub.kind == "session" then return { D.When(e), name } end
    return { "Back to the whole session", name }
end

local function runTip()
    local e = B.sub.entry
    return { D.Title(e), D.When(e) .. ", " .. Format.Duration(e.record.played) .. D.ResultText(e) }
end

local function rangeTip()
    if B.sub.kind ~= "range" then return { "Back to all of these" } end
    if B.count == 1 then return { "Everything below is about this " .. B.view.unit .. "." } end
    return { "Everything below is about these " .. ns.HistorySubject.Plural(B.count, B.view.unit) .. "." }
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
    W.Place(showing, 9, 0, 50, 26)
    showing:SetText("Showing")

    local steps = {}
    self.steps = steps
    steps.range = stepButton(line, function()
        if B.sub.kind ~= "range" then ns.History:GoRange() end
    end, rangeTip)
    -- A step opens its menu when it is lit, and is gone back to when it isn't.
    steps.session = stepButton(line, function(self)
        if B.sub.kind == "session" then sessionMenu(self) else ns.History:SelectEntry(B.session) end
    end, sessionTip)
    steps.session.pick = arrowPart(line, sessionMenu)
    steps.run = stepButton(line, runMenu, runTip)
    steps.run.pick = arrowPart(line, runMenu)

    self.separators = {}
    for i = 1, 2 do self.separators[i] = W.Triangle(line, "right", 5) end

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

-- Puts a step at `x` with `text`, at most `room` wide, and returns where it ends. `owner`: the entry
-- whose name comes first, shortened before the rest is cut.
local function drawStep(b, x, room, lit, text, owner)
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
    Theme:TextColor(label, lit and "text.value" or "text.label")
    light(b, lit)
    W.Place(b, x, 2, width + PAD, 22)
    b:Show()
    return x + width + PAD
end

local function drawArrowPart(b, x, lit)
    light(b, lit)
    W.Place(b, x - 1, 2, PICK, 22) -- the two share a border
    b:Show()
    return x - 1 + PICK
end

local function drawSeparator(i, x)
    local s = B.separators[i]
    W.Place(s, x + 5, 9)
    s:Show()
    return x + SEPARATOR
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
    local steps, filter = self.steps, v.filter
    local lit = sub.kind == "range"

    -- How many the range holds, archived sessions included.
    local count = lit and sub.count or F.Count(v)
    self.count = count
    local amount
    if lit then
        amount = count == 0 and "no " .. v.unit .. "s" or S.Plural(count, v.unit)
    else
        amount = filter.kind and S.Plural(count, "run") or Format.Number(count)
    end

    local session
    if not lit then
        if sub.kind == "session" then
            session = sub.entry
        elseif not filter.kind then
            session = v.byRecord[sub.entry.session]
        end
    end
    self.session = session

    -- Only the ones not used: hiding a button for a moment closes its tooltip and loses a click on it.
    if not session then
        steps.session:Hide()
        steps.session.pick:Hide()
    end
    if sub.kind ~= "run" then
        steps.run:Hide()
        steps.run.pick:Hide()
    end
    self.separators[1]:Hide()
    self.separators[2]:Hide()

    -- A button to pick one, after all of them, when there is one to pick.
    local pick = self.pick
    local records = v.unit == "run" and v.runs or v.sessions
    local pickWidth = 0
    if lit and #records > 0 then
        pickWidth = W.Fit(pick.label, v.unit == "run" and "Pick a run" or "Pick a session", 150) + ARROW
    end
    pick:SetShown(pickWidth > 0)

    local room = pickWidth > 0 and math.min(RANGE_MAX, LIMIT - FIRST - SEPARATOR - pickWidth) or RANGE_MAX
    local x = drawStep(steps.range, FIRST, room, lit, S.RangeName(filter) .. " (" .. amount .. ")")
    steps.range.hover:SetShown(not lit) -- lit, it leads nowhere
    if pickWidth > 0 then
        x = drawSeparator(1, x)
        W.Place(pick, x, 2, pickWidth, 22)
    end

    local n = 0
    if session then
        n = n + 1
        x = drawSeparator(n, x)
        local open = sub.kind == "session"
        local when = D.WhenInside(session)
        local text, owner = "Session: " .. when, nil
        if open then
            text = when .. ", " .. D.Title(session) .. ", " .. Format.Duration(session.record.played)
            if session.name then owner = session else text = "Session: " .. text end
        end
        x = drawStep(steps.session, x, LIMIT - x - (PICK - 1), open, text, owner)
        x = drawArrowPart(steps.session.pick, x, open)
    end
    if sub.kind == "run" then
        x = drawSeparator(n + 1, x)
        local e = sub.entry
        local text = Format.Duration(e.record.played) .. D.ResultText(e)
        if not filter.place then text = D.Title(e) .. ", " .. text end
        local owner
        if filter.kind then
            -- Without a session step, the run says when.
            owner = e.name and e or nil
            text = (owner and D.WhenInside(e) or D.When(e)) .. ", " .. text
        end
        x = drawStep(steps.run, x, LIMIT - x - (PICK - 1), true, text, owner)
        drawArrowPart(steps.run.pick, x, true)
    end

    drawStepper(self.older, 1, "controls.artStepLeft")
    drawStepper(self.newer, -1, "controls.artStepRight")
end
