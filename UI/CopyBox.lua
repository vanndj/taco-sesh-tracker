-- Taco Sesh Tracker: a box with a text to copy. Addons can't reach the clipboard or open a browser, so
-- the text sits selected in a field, ready for Ctrl+C. The report and export boxes are made of it.
local _, ns = ...
local Copy = {}
ns.CopyBox = Copy

local boxes = {}

-- Held to copy or select, so they leave the field its focus.
local MODIFIERS = { LCTRL = true, RCTRL = true, LSHIFT = true, RSHIFT = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }
-- Their own handlers close the box.
local CLOSING = { ESCAPE = true, ENTER = true, NUMPADENTER = true }

local function selectAll(edit)
    edit:SetCursorPosition(0) -- the start of the text stays in view
    edit:HighlightText()
end

local function inCombat()
    return InCombatLockdown ~= nil and InCombatLockdown()
end

-- What to do next, with and without the text selected.
function Copy.SetHint(box, selected)
    local copy = (IsMacClient and IsMacClient()) and "Cmd+C" or "Ctrl+C"
    box.hint:SetText(box.hintText(copy, selected))
end

function Copy.Close(box)
    box.edit:ClearFocus()
    box:Hide()
end

-- `hintText(copy, selected)` gives the text under the field, `copy` being the keys to press. `height`
-- makes the field one of many lines (see LiveWindow.NewBox).
function Copy.New(name, title, hintText, height)
    local box = ns.LiveWindow.NewBox(name, UIParent, title, height)
    box:SetToplevel(true)
    box.hintText = hintText

    local edit = box.edit
    -- Only what is typed is undone: the client may hold a text a little differently than it was given.
    edit:SetScript("OnTextChanged", function(self, typed)
        if typed and self:GetText() ~= box.text then
            self:SetText(box.text)
            selectAll(self)
        end
    end)
    edit:SetScript("OnEditFocusGained", function(self)
        selectAll(self)
        Copy.SetHint(box, true)
    end)
    -- The client keeps the highlight without the focus, when Ctrl+C would copy nothing.
    edit:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        Copy.SetHint(box, false)
    end)
    edit:SetScript("OnMouseUp", selectAll)
    -- Any other key gives the keyboard back to the game, so none stays stuck in the field.
    edit:SetScript("OnKeyDown", function(self, key)
        local copying = (IsControlKeyDown and IsControlKeyDown()) or (IsMetaKeyDown and IsMetaKeyDown())
        if not copying and not MODIFIERS[key] and not CLOSING[key] then self:ClearFocus() end
    end)
    edit:SetScript("OnEscapePressed", function() Copy.Close(box) end)
    edit:SetScript("OnEnterPressed", function() Copy.Close(box) end)

    box.hint = ns.Theme:FontString(box, "OVERLAY", "liveMuted")
    ns.Theme:TextColor(box.hint, "text.liveMuted")

    box.close = ns.Widgets.Button(box, 80, 22, "Close", "controls.dropdownFill", "controls.dropdownBorder")
    box.close:SetScript("OnClick", function() Copy.Close(box) end)
    boxes[#boxes + 1] = box
    return box
end

-- Puts `text` in the shown box, selected.
function Copy.Fill(box, text)
    box.text = text
    box.edit:SetText(text)
    box.edit:SetFocus()
    selectAll(box.edit)
    Copy.SetHint(box, true)
end

-- A focused field takes the movement keys, so the boxes stay shut during a fight. `what` is "report" or "export".
function Copy.Refused(what)
    if not inCombat() then return false end
    ns.Print("The " .. what .. " box doesn't open during a fight. Try again after the fight.")
    return true
end

ns:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    for _, box in ipairs(boxes) do Copy.Close(box) end
end)
