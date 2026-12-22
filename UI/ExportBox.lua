-- Taco Sesh Tracker: the box that takes the history out of the game (Export.lua), ready to copy. Each
-- pick of a format takes the history as it is then; in between the text stays as it is, for the player
-- may be copying it.
local _, ns = ...
local X = ns:NewModule("ExportBox")
local Copy, E, W, Theme = ns.CopyBox, ns.Export, ns.Widgets, ns.Theme

local WIDTH, FIELD, BUTTON, GAP, PAD = 480, 150, 22, 8, 8
local SEGMENT, ROW, STEP, COUNT = 70, 20, 22, 100 -- the format switch; the arrows between parts and their text
local TABLE_WIDTH = 6000     -- table rows stay on one line each and run out of view
local SMALLEST = 2000        -- the least a part is made to hold

X.picked = "sessions" -- the format last picked

local function hintText(copy, selected)
    if not X.parts then return "" end
    if not selected then return "Click the text to select it, then press " .. copy .. "." end
    local text = "Press " .. copy .. " to copy, then paste it into "
        .. (X.format == "text" and "Discord or your notes." or "Excel or Google Sheets.")
    if #X.parts == 1 then return text end
    return text .. "\n" .. (X.part == 1 and "Copy every part, and paste each one under the last." or "Paste this part under the last row of part " .. X.part - 1 .. ".")
end

local function create()
    local box = Copy.New("TacoSeshExport", "Export history", hintText, FIELD)
    box:SetPoint("CENTER", 0, 60)
    box:SetScript("OnHide", function(self) -- also when Escape hides it without the focus
        self:Hide() -- with the whole interface hidden, it would come back empty
        self.edit:ClearFocus()
        X.spec, X.parts, self.text = nil, nil, ""
        self.edit:SetText("")
    end)

    local choices = {}
    for i, f in ipairs(E.FORMATS) do choices[i] = { key = f.key, text = f.text, width = SEGMENT } end
    box.switch = ns.HistoryChart.Segments(box, 0, 0, choices, function(key) X.picked = key; X:SetFormat(key) end)
    for key, tip in pairs({ sessions = { "Sessions", "A table with a row for each session, for a spreadsheet." },
        runs = { "Runs", "A table with a row for each dungeon, raid, battleground and manual run, for a spreadsheet." },
        text = { "Text", "Totals and the latest sessions or runs, to read." } }) do
        W.Tooltip(box.switch[key], function() return tip end)
    end

    local function arrow(way, step)
        local b = W.Button(box, STEP, ROW, "", "controls.dropdownFill", "controls.dropdownBorder")
        b.triangle = W.Triangle(b, way, 4)
        b.triangle:SetPoint("CENTER")
        b:SetScript("OnClick", function() X:ShowPart(X.part + step) end)
        return b
    end
    box.back, box.next = arrow("left", -1), arrow("right", 1)
    box.count = Theme:FontString(box, "OVERLAY", "live")
    Theme:TextColor(box.count, "text.value")
    box.count:SetJustifyH("CENTER")

    box.info = Theme:FontString(box, "OVERLAY", "live") -- what is in it
    Theme:TextColor(box.info, "text.value")
    box.note = Theme:FontString(box, "OVERLAY", "liveMuted")
    Theme:TextColor(box.note, "text.liveMuted")
    for _, fs in ipairs({ box.info, box.note, box.hint }) do fs:SetJustifyH("LEFT") end
    return box
end

-- Places a text of as many lines as it turns out to need; returns the y under it.
local function placeText(fs, side, y)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", side, y)
    fs:SetWidth(WIDTH - 2 * side)
    return y - math.ceil(fs:GetStringHeight() or 12)
end

-- The format on the left, the parts on the right.
local function placeControls(box, side, y)
    for i, f in ipairs(E.FORMATS) do
        W.Place(box.switch[f.key], side + (i - 1) * (SEGMENT - 1), -y)
    end
    ns.HistoryChart.SetActive(box.switch, X.format)
    local many = X.parts ~= nil and #X.parts > 1
    for _, region in ipairs({ box.back, box.count, box.next }) do region:SetShown(many) end
    if many then
        local right = WIDTH - side
        W.Place(box.next, right - STEP, -y)
        W.Place(box.count, right - STEP - COUNT, -y + 4, COUNT, 12)
        W.Place(box.back, right - 2 * STEP - COUNT, -y)
        box.count:SetText("Part " .. X.part .. " of " .. #X.parts)
        for b, on in pairs({ [box.back] = X.part > 1, [box.next] = X.part < #X.parts }) do
            b:SetEnabled(on)
            b:SetAlpha(on and 1 or Theme:Number("controls.disabledAlpha", 1))
            W.Face(b, b == box.back and "controls.artStepLeft" or "controls.artStepRight", { b.triangle })
        end
    end
    return y - ROW
end

local function layout(box)
    local side, y, art = ns.LiveWindow.LayoutBoxTop(box, function(side, y)
        y = placeControls(box, side, y - 2) - GAP
        y = placeText(box.info, side, y) - 2
        return placeText(box.note, side, y) - GAP
    end)
    box.edit:SetWidth(X.format == "text" and WIDTH - 2 * side or TABLE_WIDTH)
    y = placeText(box.hint, side, y - GAP) - GAP
    box.close:ClearAllPoints()
    box.close:SetPoint("TOP", 0, y)
    W.Face(box.close, "controls.artButton")
    box:SetSize(WIDTH, -y + BUTTON + PAD + (art and tonumber(art.bottom) or 0))
end

function X:ShowPart(i)
    if not self.parts or not self.parts[i] then return end
    local box = self.box
    self.part = i
    if box.field.SetVerticalScroll then box.field:SetVerticalScroll(0) end
    Copy.SetHint(box, true)
    layout(box) -- before the text, so that the client works out its lines only once
    Copy.Fill(box, self.parts[i])
end

-- Whether the field held all of the text it was given.
local function heldAll(box)
    return #(box.edit:GetText() or "") >= #box.text
end

-- What History shows now, so that the scope, counts, parts and totals of a text belong together. Once
-- History is closed, what it showed last.
local function currentSpec(self)
    local H = ns.History
    if not self.spec or H.frame and H.frame:IsShown() then self.spec = E.Spec() end
    return self.spec
end

function X:SetFormat(format)
    local box = self.box
    if not box or not box:IsShown() then return end
    self.format = format
    local out = E.Make(E.Collect(currentSpec(self)), format)
    box.info:SetText(out.scope)
    box.note:SetText(out.note)
    if not out.lines then
        self.parts, self.part = nil, nil
        box.edit:ClearFocus()
        box.text = ""
        box.edit:SetText("")
        Copy.SetHint(box, false)
        layout(box)
        return
    end
    local limit = E.PART
    repeat
        self.parts = E.Parts(out.lines, limit)
        self:ShowPart(1)
        limit = limit / 2
    until heldAll(box) or limit < SMALLEST
    if not heldAll(box) then
        box.note:SetText("The game's text field cut this off: it isn't complete.")
        layout(box)
    end
end

function X:Open()
    if Copy.Refused("export") then return end
    local box = self.box or create()
    self.box = box
    self.spec = nil
    -- With a type or a place, the runs are what the history is about.
    local format = self.picked == "sessions" and currentSpec(self).filter.kind and "runs" or self.picked
    box:Show()
    box:Raise() -- History is in the same strata
    self:SetFormat(format)
end

function X:Close()
    if self.box then Copy.Close(self.box) end
end

ns:On("THEME_CHANGED", function()
    if X.box and X.box:IsShown() then layout(X.box) end
end)
