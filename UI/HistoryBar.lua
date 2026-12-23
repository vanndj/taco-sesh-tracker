-- Taco Sesh Tracker: the strip over the history chart: which days, which runs or place, and the
-- totals of what that leaves. It is only there while it is open or a filter is set; the chart
-- gives up a little height for it, so the window keeps its size.
local _, ns = ...
local B = {}
ns.HistoryBar = B

local F, W, Theme = ns.HistoryFilter, ns.Widgets, ns.Theme

local LEFT, TOP, WIDTH, HEIGHT = 20, 95, 780, 24
local WHAT, CLEAR = 170, 84 -- the widest the place gets, and the clear button

local function rangeMenu(owner)
    local items = {}
    for i, range in ipairs(F.RANGES) do
        items[i] = { text = range.text, on = B.filter.range == range.key, func = function() ns.History:SetRange(range.key) end }
    end
    W.Menu(owner, items, "TacoSeshHistoryMenu")
end

local function whatMenu(owner)
    local filter = B.filter
    local items = { { text = "Everything", on = filter.kind == nil, func = function() ns.History:SetWhat() end } }
    for _, group in ipairs(F.Places(ns.History:View())) do
        local kind = group.kind.key
        items[#items + 1] = { text = group.kind.title, title = true }
        items[#items + 1] = { text = group.kind.all, on = filter.kind == kind and not filter.place, func = function() ns.History:SetWhat(kind) end }
        for _, x in ipairs(group.places) do
            items[#items + 1] = { text = x.text, on = filter.place ~= nil and ns.HistoryData.SamePlace(filter.place, x.place),
                func = function() ns.History:SetWhat(kind, x.place) end }
        end
    end
    W.Menu(owner, items, "TacoSeshHistoryMenu")
end

function B:Create(f)
    local bar = CreateFrame("Frame", nil, f)
    W.Place(bar, LEFT, TOP, WIDTH, HEIGHT)
    self.frame = bar
    self.range = W.Dropdown(bar, 90, rangeMenu)
    self.what = W.Dropdown(bar, WHAT, whatMenu)
    self.clear = ns.HistoryChart.Segments(bar, WIDTH, 1, { { key = "clear", text = "Clear filter", width = CLEAR } },
        function() ns.History:ClearFilter() end)
    local host = CreateFrame("Frame", nil, bar)
    host:EnableMouse(true) -- for the tooltip
    W.PassDrag(host)
    host.text = W.Text(host, "body")
    host.text:SetPoint("LEFT")
    W.Tooltip(host, function() return B.view and F.LineTip(B.view, B.total, B.q) or nil end)
    self.line = host
    bar:Hide()
end

local function drawDropdown(b, text, x, max)
    local width = W.Fit(b.label, text, max - 30) + 30
    W.Place(b, x, 1, width, 22)
    W.Face(b, "controls.artDropdown", { b.triangle })
    return x + width
end

-- `total` is nil while the strip is closed.
function B:Draw(v, total, q)
    self.view, self.total, self.q, self.filter = total and v, total, q, v.filter
    self.frame:SetShown(total ~= nil)
    if not total then return end
    local x = drawDropdown(self.range, F.RangeText(v.filter), 0, 100)
    x = drawDropdown(self.what, F.WhatText(v.filter), x + 6, WHAT) + 12
    -- With all characters, or only an archive, and no filter there is nothing to clear, and the totals stay.
    local active = F.Active(v.filter)
    local clear = self.clear.clear
    clear:SetShown(active or (not v.all and #v.entries > 0))
    clear.label:SetText(active and "Clear filter" or "Close")
    ns.HistoryChart.SetActive(self.clear, nil)
    local room = WIDTH - x - (clear:IsShown() and CLEAR + 10 or 0)
    W.Place(self.line, x, 0, room, HEIGHT)
    local fs = self.line.text
    W.Fit(fs, F.Line(v, total, q, function(text)
        fs:SetWidth(0)
        fs:SetText(text)
        return fs:GetStringWidth() <= room - 2
    end), room)
end
