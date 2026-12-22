test("minimap clicks toggle history and live window", function()
    local ns = boot()
    local liveBefore = ns.LiveWindow.frame:IsShown()
    ns.MinimapButton:OnClick("RightButton"); eq(ns.LiveWindow.frame:IsShown(), not liveBefore)
    ns.MinimapButton:OnClick("LeftButton"); eq(ns.History.frame:IsShown(), true)
end)

test("minimap toggle saves hide", function()
    local ns = boot(); SlashCmdList.TACOSESH("minimap")
    eq(TacoSeshDB.settings.minimap.hide, true); eq(ns.MinimapButton.button:IsShown(), false)
end)

test("tooltip lines show session time", function()
    local ns = boot(); ns.Session:Current().played = 720
    ok(table.concat(ns.MinimapButton:TooltipLines(), "\n"):find("12m"))
end)

test("the button's click script routes to OnClick", function()
    local ns = boot()
    ns.MinimapButton.button:Click("LeftButton")
    eq(ns.History.frame:IsShown(), true)
end)

test("texture paths keep their backslashes", function()
    boot()
    ok(#mock.textures > 0)
    for _, path in ipairs(mock.textures) do
        if type(path) == "string" then ok(path:find("\\", 1, true), "bad texture path: " .. path) end
    end
end)
