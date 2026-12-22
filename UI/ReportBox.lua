-- Taco Sesh Tracker: the box with the link for reporting a problem, ready to copy.
local _, ns = ...
local Report = ns:NewModule("ReportBox")
local Copy = ns.CopyBox

-- Only the addon's version goes into the link: nothing about the player.
local URL = "https://github.com/vanndj/taco-sesh-tracker/issues/new?template=bug_report.yml&version="

local WIDTH, HINT, BUTTON, GAP, PAD = 320, 30, 22, 8, 8

local function hintText(copy, selected)
    return selected and ("Press " .. copy .. " to copy the link,\nthen paste it into your browser.")
        or ("Click the link to select it,\nthen press " .. copy .. ".")
end

local function create()
    local box = Copy.New("TacoSeshReport", "Report a problem", hintText)
    box:SetPoint("CENTER", 0, 120)
    return box
end

local function layout(box)
    local side, y, art = ns.LiveWindow.LayoutBoxTop(box)
    y = y - GAP
    box.hint:ClearAllPoints()
    box.hint:SetPoint("TOPLEFT", side, y)
    box.hint:SetWidth(WIDTH - 2 * side)
    y = y - HINT - GAP
    box.close:ClearAllPoints()
    box.close:SetPoint("TOP", 0, y)
    ns.Widgets.Face(box.close, "controls.artButton")
    local bottom = art and tonumber(art.bottom) or 0
    box:SetSize(WIDTH, -y + BUTTON + PAD + bottom)
end

function Report:Open()
    if Copy.Refused("report") then return end
    local box = self.box or create()
    self.box = box
    layout(box)
    box:Show()
    box:Raise() -- History is in the same strata
    Copy.Fill(box, URL .. ns.VERSION)
end

function Report:Close()
    if self.box then Copy.Close(self.box) end
end

ns:On("THEME_CHANGED", function()
    if Report.box and Report.box:IsShown() then layout(Report.box) end
end)
