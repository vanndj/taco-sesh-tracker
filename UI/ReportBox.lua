-- Taco Sesh Tracker: the box with the link for reporting a problem. Addons can't open a browser,
-- so the link sits selected in a text field, ready to copy.
local _, ns = ...
local Report = ns:NewModule("ReportBox")

-- Only the addon's version goes into the link: nothing about the player.
local URL = "https://github.com/vanndj/taco-sesh-tracker/issues/new?template=bug_report.yml&version="

local WIDTH, HINT, BUTTON, GAP, PAD = 320, 30, 22, 8, 8
-- Held to copy or select, so they leave the field its focus.
local MODIFIERS = { LCTRL = true, RCTRL = true, LSHIFT = true, RSHIFT = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }
-- Their own handlers close the box.
local CLOSING = { ESCAPE = true, ENTER = true, NUMPADENTER = true }

local function selectLink(edit)
    edit:SetCursorPosition(0) -- the start of the link stays in view
    edit:HighlightText()
end

-- What to do next, with and without the link selected.
local function setHint(box, selected)
    local copy = (IsMacClient and IsMacClient()) and "Cmd+C" or "Ctrl+C"
    box.hint:SetText(selected and ("Press " .. copy .. " to copy the link,\nthen paste it into your browser.")
        or ("Click the link to select it,\nthen press " .. copy .. "."))
end

local function inCombat()
    return InCombatLockdown ~= nil and InCombatLockdown()
end

local function create()
    local box = ns.LiveWindow.NewBox("TacoSeshReport", UIParent, "Report a problem")
    box:SetPoint("CENTER", 0, 120)
    box:SetToplevel(true)

    local edit = box.edit
    edit:SetScript("OnTextChanged", function(self)
        if self:GetText() ~= box.link then
            self:SetText(box.link)
            selectLink(self)
        end
    end)
    edit:SetScript("OnEditFocusGained", function(self)
        selectLink(self)
        setHint(box, true)
    end)
    -- The client keeps the highlight without the focus, when Ctrl+C would copy nothing.
    edit:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        setHint(box, false)
    end)
    edit:SetScript("OnMouseUp", selectLink)
    -- Any other key gives the keyboard back to the game, so none stays stuck in the field.
    edit:SetScript("OnKeyDown", function(self, key)
        local copying = (IsControlKeyDown and IsControlKeyDown()) or (IsMetaKeyDown and IsMetaKeyDown())
        if not copying and not MODIFIERS[key] and not CLOSING[key] then self:ClearFocus() end
    end)
    edit:SetScript("OnEscapePressed", function() Report:Close() end)
    edit:SetScript("OnEnterPressed", function() Report:Close() end)

    box.hint = ns.Theme:FontString(box, "OVERLAY", "liveMuted")
    ns.Theme:TextColor(box.hint, "text.liveMuted")

    box.close = ns.Widgets.Button(box, 80, BUTTON, "Close", "controls.dropdownFill", "controls.dropdownBorder")
    box.close:SetScript("OnClick", function() Report:Close() end)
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

-- A focused field takes the movement keys, so the box stays shut during a fight.
function Report:Open()
    if inCombat() then
        ns.Print("The report box doesn't open during a fight. Try again after the fight.")
        return
    end
    local box = self.box or create()
    self.box = box
    box.link = URL .. ns.VERSION
    layout(box)
    box:Show()
    box:Raise() -- History is in the same strata
    box.edit:SetText(box.link)
    box.edit:SetFocus()
    selectLink(box.edit)
    setHint(box, true)
end

function Report:Close()
    if not self.box then return end
    self.box.edit:ClearFocus()
    self.box:Hide()
end

ns:RegisterEvent("PLAYER_REGEN_DISABLED", function() Report:Close() end)

ns:On("THEME_CHANGED", function()
    if Report.box and Report.box:IsShown() then layout(Report.box) end
end)
