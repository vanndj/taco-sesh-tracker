-- Reporting a problem: the box with the link to the GitHub issue form.

local URL = "https://github.com/vanndj/taco-sesh-tracker/issues/new?template=bug_report.yml&version="

local function open(setup)
    local ns = boot(setup)
    SlashCmdList.TACOSESH("bug")
    return ns, ns.ReportBox.box
end

local function printed()
    return table.concat(mock.printed, "\n")
end

local function press(box, key)
    box.edit:GetScript("OnKeyDown")(box.edit, key)
end

local function type_(box, text)
    box.edit._text = text
    box.edit:GetScript("OnTextChanged")(box.edit, true)
end

local function closed(box)
    eq(box:IsShown(), false, "box shown")
    eq(box.edit:HasFocus(), false, "keyboard focus")
end

test("/taco bug opens the box with the link selected", function()
    local ns, box = open()
    eq(box:IsShown(), true)
    eq(box.edit:GetText(), URL .. ns.VERSION)
    ok(ns.VERSION:match("^[%w%.%-]+$"), "the version needs no escaping")
    eq(box.edit:HasFocus(), true)
    ok(box.edit._highlighted, "selected")
    eq(box.edit._autoFocus, false)
    ok(box.hint:GetText():find("Ctrl+C", 1, true))
    ok(box.hint:GetText():find("browser", 1, true))
end)

test("the link carries only the version, nothing about the player", function()
    local ns, box = open(function(m) m.playerName, m.realm = "Zzyzx", "Qwerty" end)
    local link = box.edit:GetText()
    eq(link, URL .. ns.VERSION)
    ok(not link:find("Zzyzx", 1, true) and not link:find("Qwerty", 1, true))
end)

test("/taco help lists /taco bug", function()
    boot()
    SlashCmdList.TACOSESH("help")
    ok(printed():find("/taco bug", 1, true))
end)

test("the settings page has a Report a problem button that opens the box", function()
    local ns = boot()
    local button
    for _, init in ipairs(mock.settings.initializers) do
        if init.buttonText == "Report a problem" then button = init end
    end
    ok(button, "no button")
    button.click()
    eq(ns.ReportBox.box:IsShown(), true)
    eq(ns.ReportBox.box._strata, "DIALOG", "above the settings window")
end)

test("a client without settings buttons still gets the whole page", function()
    local ns = boot(function() CreateSettingsButtonInitializer = nil end)
    ok(mock.settings.registered)
    ok(mock.settings.byVariable.TACOSESH_THEME)
    for _, h in ipairs(mock.settings.headers) do ok(h ~= "Help", "an empty section") end
    SlashCmdList.TACOSESH("bug")
    eq(ns.ReportBox.box:IsShown(), true)
end)

test("a button that fails to build leaves the page registered", function()
    local reported
    boot(function()
        CreateSettingsButtonInitializer = function() error("changed") end
        geterrorhandler = function() return function(e) reported = e end end
    end)
    geterrorhandler = nil
    ok(mock.settings.registered)
    ok(reported)
end)

test("it is not in the right-click menu", function()
    local ns = boot()
    for _, item in ipairs(ns.LiveWindow:MenuItems()) do ok(not item.text:find("Report", 1, true)) end
end)

test("typing does not change the link", function()
    local ns, box = open()
    box.edit._highlighted = nil
    type_(box, "x")
    eq(box.edit:GetText(), URL .. ns.VERSION)
    ok(box.edit._highlighted)
    type_(box, "")
    eq(box.edit:GetText(), URL .. ns.VERSION)
end)

test("a normal key gives the keyboard back to the game", function()
    local ns, box = open()
    press(box, "W")
    eq(box.edit:HasFocus(), false)
    eq(box:IsShown(), true)
end)

test("the copy keys keep the focus", function()
    local ns, box = open()
    for _, key in ipairs({ "LCTRL", "RCTRL", "LMETA", "RMETA", "LSHIFT", "LALT" }) do
        press(box, key)
        eq(box.edit:HasFocus(), true, key)
    end
    mock.ctrl = true
    press(box, "C")
    eq(box.edit:HasFocus(), true, "Ctrl+C")
    press(box, "A")
    eq(box.edit:HasFocus(), true, "Ctrl+A")
    mock.ctrl, mock.meta = false, true
    press(box, "C")
    eq(box.edit:HasFocus(), true, "Cmd+C")
end)

test("clicking the field selects the whole link again", function()
    local ns, box = open()
    press(box, "W")
    box.edit._highlighted = nil
    box.edit:SetFocus()
    box.edit:GetScript("OnEditFocusGained")(box.edit)
    ok(box.edit._highlighted)
    box.edit._highlighted = nil
    box.edit:GetScript("OnMouseUp")(box.edit)
    ok(box.edit._highlighted)
end)

test("Escape, Enter and Close close it, and it opens again selected", function()
    local ns, box = open()
    box.edit:GetScript("OnEscapePressed")(box.edit)
    closed(box)
    SlashCmdList.TACOSESH("bug")
    box.edit:GetScript("OnEnterPressed")(box.edit)
    closed(box)
    SlashCmdList.TACOSESH("bug")
    box.close:Click()
    closed(box)
    box.edit._highlighted = nil
    SlashCmdList.TACOSESH("bug")
    eq(box:IsShown(), true); ok(box.edit._highlighted)
    local found
    for _, n in ipairs(UISpecialFrames) do if n == "TacoSeshReport" then found = true end end
    ok(found, "Escape without focus")
end)

test("opening twice keeps one box", function()
    local ns, box = open()
    local made = mock.created
    SlashCmdList.TACOSESH("bug")
    eq(ns.ReportBox.box, box); eq(mock.created, made)
    eq(box.edit:HasFocus(), true)
end)

test("a fight closes it", function()
    local ns, box = open()
    FireEvent("PLAYER_REGEN_DISABLED")
    closed(box)
end)

test("in a fight it says so instead of opening, and does not pop up afterwards", function()
    local ns = boot()
    mock.combat = true
    SlashCmdList.TACOSESH("bug")
    ok(not (ns.ReportBox.box and ns.ReportBox.box:IsShown()))
    ok(printed():find("after the fight", 1, true))
    mock.combat = false
    FireEvent("PLAYER_REGEN_ENABLED")
    ok(not (ns.ReportBox.box and ns.ReportBox.box:IsShown()))
end)

test("it works with the live window hidden", function()
    local ns = boot()
    ns.LiveWindow:SetShown(false)
    SlashCmdList.TACOSESH("bug")
    eq(ns.ReportBox.box:IsVisible(), true)
end)

test("every theme lays the box out, also while it is open", function()
    local ns, box = open()
    local seen = 0
    for _, theme in ipairs(ns.Theme:List()) do
        ns.Theme:SetTheme(theme.key)
        eq(box:IsShown(), true, theme.key)
        ok(box._width >= 300 and box._height > 60, theme.key)
        local field, hint, close = -box.edit._points[1][3], -box.hint._points[1][3], -box.close._points[1][3]
        ok(field < hint and hint < close and close < box._height, theme.key .. " rows overlap")
        eq(box.edit:GetText(), URL .. ns.VERSION, theme.key)
        seen = seen + 1
    end
    ok(seen > 10, "expected every theme")
end)

test("without the focus nothing looks selected, and the hint says to click", function()
    local ns, box = open()
    press(box, "W")
    eq(box.edit._highlighted, false)
    ok(box.hint:GetText():find("Click the link", 1, true))
    box.edit:SetFocus()
    box.edit:GetScript("OnEditFocusGained")(box.edit)
    eq(box.edit._highlighted, true)
    ok(box.hint:GetText():find("Press Ctrl+C", 1, true))
end)

test("Enter keeps the focus until it closes the box", function()
    local ns, box = open()
    for _, key in ipairs({ "ENTER", "NUMPADENTER" }) do
        press(box, key)
        eq(box.edit:HasFocus(), true, key)
    end
end)

test("on a Mac the hint names Cmd+C", function()
    local ns, box = open(function() IsMacClient = function() return true end end)
    IsMacClient = nil
    ok(box.hint:GetText():find("Cmd+C", 1, true))
end)
