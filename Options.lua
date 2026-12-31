-- Taco Sesh Tracker: the page under Options > AddOns, the key bindings, the entry in the addon menu
-- by the minimap, and the tip for new players.
--
-- Every setting on the page is one entry of a list: Options:Add({ key, type, name, tooltip, default,
-- get, set }). `type` is "checkbox", "slider" (with min, max, step, suffix) or "dropdown" (with
-- choices(), a list of { value, text, group, disabled }). `character = true` marks one saved per
-- character. get() must never return nil. Whatever changes a value away from the page fires
-- SETTING_CHANGED with its key, so an open page follows.
local _, ns = ...
local Options = ns:NewModule("Options")

local PAGE = "Taco Sesh Tracker"
local TIP_DELAY = 5 -- the chat is busy right after login

Options.entries = {}
local byKey = {}

local function variableOf(key)
    return "TACOSESH_" .. key:upper()
end

function Options:Add(entry)
    if byKey[entry.key] then return end
    byKey[entry.key] = entry
    self.entries[#self.entries + 1] = entry
    if self.category then self:Build(self.category, entry) end
end

---------------------------------------------------------------------------
-- The settings. The setters are the ones the live window's menu and the slash commands use.
---------------------------------------------------------------------------
local function live()
    return ns.db.settings.live
end

local function heroChoices()
    local list, s = {}, ns.LiveWindow:Shown()
    for _, c in ipairs(ns.LiveWindow.HERO_CHOICES) do
        list[#list + 1] = { value = c.key, text = c.text, disabled = not ns.LiveWindow:PinUsable(c.key, s) }
    end
    return list
end

local function themeChoices()
    local list = {}
    for _, t in ipairs(ns.Theme:List()) do list[#list + 1] = { value = t.key, text = t.name, group = t.group } end
    return list
end

local QUALITIES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic" }

local function qualityChoices()
    local list = {}
    for i = 0, #QUALITIES do
        list[#list + 1] = { value = i, text = _G["ITEM_QUALITY" .. i .. "_DESC"] or QUALITIES[i] }
    end
    return list
end

Options:Add({ key = "liveShown", type = "checkbox", name = "Show the live window", default = true,
    tooltip = "The small window with this session's numbers.",
    get = function() return live().shown == true end,
    set = function(on) ns.LiveWindow:SetShown(on) end })
Options:Add({ key = "locked", type = "checkbox", name = "Lock the live window's position", default = false,
    tooltip = "Stops the live window being moved or resized with the mouse.",
    get = function() return live().locked == true end,
    set = function(on) ns.LiveWindow:SetLocked(on) end })
Options:Add({ key = "compact", type = "checkbox", name = "Minimize the live window", default = false,
    tooltip = "Shrinks the live window to two lines.",
    get = function() return live().compact == true end,
    set = function(on) ns.LiveWindow:SetCompact(on) end })
Options:Add({ key = "scale", type = "slider", name = "Live window size", default = 100,
    min = 60, max = 150, step = 1, suffix = "%",
    tooltip = "The corner of the live window can also be dragged to resize it.",
    get = function() return math.floor((tonumber(live().scale) or 1) * 100 + 0.5) end,
    set = function(percent) ns.LiveWindow:SetScale(percent / 100) end })
Options:Add({ key = "hero", type = "dropdown", name = "Big number", default = "auto", choices = heroChoices,
    tooltip = "What the live window shows large. Automatic follows what you are doing. "
        .. "Greyed choices have nothing to show yet.",
    -- A pin with nothing to show counts as Automatic, as in the menu.
    get = function()
        local pin = live().hero
        return ns.LiveWindow:PinUsable(pin, ns.LiveWindow:Shown()) and pin or "auto"
    end,
    set = function(key) ns.LiveWindow:SetHero(key) end })
Options:Add({ key = "minimap", type = "checkbox", name = "Show the minimap button", default = true,
    tooltip = "A button on the minimap for History and the live window.",
    get = function() return not ns.db.settings.minimap.hide end,
    set = function(on) ns.MinimapButton:SetShown(on) end })
Options:Add({ key = "notableQuality", type = "dropdown", name = "Lowest quality in the notable loot list",
    default = 2, choices = qualityChoices,
    tooltip = "Items of this quality or better are listed by name. Applies to loot from now on.",
    get = function() return tonumber(ns.db.settings.notableQuality) or 2 end,
    set = function(quality)
        ns.db.settings.notableQuality = quality
        ns:Fire("SETTING_CHANGED", "notableQuality")
    end })
Options:Add({ key = "showAuctionValue", type = "checkbox", name = "Show auction value", default = true,
    tooltip = "Farm value (auction): farm value with looted items at Auctionator's last scanned prices, "
        .. "before the auction house cut. An estimate. Needs Auctionator. Turning this off hides it, also as "
        .. "the big number and in History. It is still recorded, and in the export tables.",
    get = function() return ns.db.settings.showAuctionValue == true end,
    set = function(on)
        ns.db.settings.showAuctionValue = on == true
        ns:Fire("SETTING_CHANGED", "showAuctionValue")
    end })
Options:Add({ key = "theme", type = "dropdown", name = "Theme for this character", default = "default", character = true,
    choices = themeChoices,
    tooltip = "Colors and art for Taco Sesh's windows. Each character has its own.",
    get = function() return ns.Theme:ActiveKey() end,
    set = function(key) ns.Theme:SetTheme(key) end })

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local NEEDED = { "RegisterVerticalLayoutCategory", "RegisterAddOnCategory", "RegisterProxySetting", "CreateCheckbox",
    "CreateSliderOptions", "CreateSlider", "CreateDropdown", "CreateControlTextContainer", "NotifyUpdate",
    "OpenToCategory" }

local function available()
    if type(Settings) ~= "table" or type(Settings.VarType) ~= "table" then return false end
    for _, name in ipairs(NEEDED) do
        if type(Settings[name]) ~= "function" then return false end
    end
    return true
end

local function report(err)
    if geterrorhandler then geterrorhandler()(err) end
end

-- The menu of a dropdown is made here rather than by the game, to grey choices and group themes.
local function fillMenu(root, entry, setting)
    local groups = {}
    local function selected(value) return setting:GetValue() == value end
    local function pick(value)
        -- A greyed pin reads as Automatic; picking Automatic must still replace it.
        if setting:GetValue() == value then entry.set(value) else setting:SetValue(value) end
    end
    local grouped = {}
    local function radio(parent, c)
        local button = parent:CreateRadio(c.text, selected, pick, c.value)
        if c.disabled then button:SetEnabled(false) end
    end
    for _, c in ipairs(entry.choices()) do
        if c.group then grouped[#grouped + 1] = c else radio(root, c) end
    end
    for _, c in ipairs(grouped) do
        groups[c.group] = groups[c.group] or root:CreateButton(c.group)
        radio(groups[c.group], c)
    end
end

function Options:Build(category, entry)
    local done, err = pcall(function()
        local kind = type(entry.default)
        local varType = kind == "boolean" and Settings.VarType.Boolean
            or kind == "number" and Settings.VarType.Number or Settings.VarType.String
        -- The control already shows what was picked on it: telling it again would play its sound twice.
        local function set(value)
            self.applying = entry.key
            local set_, failed = pcall(entry.set, value)
            self.applying = nil
            if not set_ then report(failed) end
        end
        local setting = Settings.RegisterProxySetting(category, variableOf(entry.key), varType, entry.name,
            entry.default, entry.get, set)
        if entry.type == "slider" then
            local options = Settings.CreateSliderOptions(entry.min, entry.max, entry.step)
            local mixin = MinimalSliderWithSteppersMixin
            if mixin and options.SetLabelFormatter then
                options:SetLabelFormatter(mixin.Label.Right, function(value)
                    return math.floor(value + 0.5) .. (entry.suffix or "")
                end)
            end
            Settings.CreateSlider(category, setting, options, entry.tooltip)
        elseif entry.type == "dropdown" then
            local initializer = Settings.CreateDropdown(category, setting, function()
                local container = Settings.CreateControlTextContainer()
                for _, c in ipairs(entry.choices()) do container:Add(c.value, c.text) end
                return container:GetData()
            end, entry.tooltip)
            initializer.customMenuGenerator = function(_, root) fillMenu(root, entry, setting) end
            -- The arrows beside a dropdown would step onto greyed choices.
            if initializer.data then initializer.data.forceSteppersHidden = true end
        else
            Settings.CreateCheckbox(category, setting, entry.tooltip)
        end
    end)
    if not done then report(err) end
end

local function header(layout, text)
    if layout and CreateSettingsListSectionHeaderInitializer then
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
end

-- A settings page button. A client without it keeps the page and /taco bug.
local function addReportButton(layout)
    if not (layout and CreateSettingsButtonInitializer) then return end
    local done, err = pcall(function()
        local button = CreateSettingsButtonInitializer("Found a problem?", "Report a problem",
            function() ns.ReportBox:Open() end,
            "Shows a link to copy into your browser to report it on GitHub.", true)
        header(layout, "Help")
        layout:AddInitializer(button)
    end)
    if not done then report(err) end
end

function Options:Register()
    -- Tried once: the game refuses a setting registered a second time.
    if self.tried or not available() then return end
    self.tried = true
    local done, err = pcall(function()
        local category, layout = Settings.RegisterVerticalLayoutCategory(PAGE)
        header(layout, "All characters")
        for _, entry in ipairs(self.entries) do
            if not entry.character then self:Build(category, entry) end
        end
        header(layout, "This character")
        for _, entry in ipairs(self.entries) do
            if entry.character then self:Build(category, entry) end
        end
        addReportButton(layout)
        Settings.RegisterAddOnCategory(category)
        self.category = category
    end)
    if not done then report(err) end
end

local function inCombat()
    return InCombatLockdown ~= nil and InCombatLockdown()
end

-- The game doesn't let an addon open its options window during a fight.
function Options:Open()
    if ns.ready then self:Register() end -- asked for before the world appeared
    if not self.category then
        ns.Print("This version of the game has no settings page for addons. "
            .. "Right-click the live window for the options.")
        return
    end
    if inCombat() then
        if not self.pending then
            ns.Print("The settings page can't open in combat. It will open when the fight ends.")
        end
        self.pending = true
        return
    end
    Settings.OpenToCategory(self.category:GetID())
end

ns:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if Options.pending then
        Options.pending = false
        Options:Open()
    end
end)

local function refresh(key)
    if Options.category and byKey[key] and Options.applying ~= key then Settings.NotifyUpdate(variableOf(key)) end
end

ns:On("SETTING_CHANGED", function(key)
    refresh(key)
    if key == "showAuctionValue" then refresh("hero") end -- without it the auction choice is greyed
end)
ns:On("THEME_CHANGED", function() refresh("theme") end)
-- What a pin can show starts over. A closed session fires this with none, just before the next one.
ns:On("SESSION_CHANGED", function(s) if s then refresh("hero") end end)
ns:On("RUN_CHANGED", function() refresh("hero") end)

---------------------------------------------------------------------------
-- Key bindings (Bindings.xml, which the client loads by its name)
---------------------------------------------------------------------------
BINDING_HEADER_TACOSESH = PAGE
BINDING_NAME_TACOSESH_HISTORY = "Open or close History"
BINDING_NAME_TACOSESH_LIVE = "Show or hide the live window"
BINDING_NAME_TACOSESH_NEWSESSION = "Start a new session"

local BOUND = { history = "", live = "live", new = "new" } -- action -> /taco command

function TacoSesh_Binding(action)
    if BOUND[action] then ns.HandleSlash(BOUND[action]) end
end

---------------------------------------------------------------------------
-- The addon menu by the minimap (AddonCompartmentFunc in the .toc)
---------------------------------------------------------------------------
function TacoSesh_OnAddonCompartmentClick(_, button)
    if not ns.ready then return end
    if button == "RightButton" then
        Options:Open()
    elseif ns.History then
        ns.History:Toggle()
    end
end

function TacoSesh_OnAddonCompartmentEnter(_, owner)
    if not GameTooltip or type(owner) ~= "table" then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(PAGE)
    local r, g, b = ns.Theme:Color("text.tipHint")
    GameTooltip:AddLine("Left-click: history", r, g, b)
    GameTooltip:AddLine("Right-click: settings", r, g, b)
    GameTooltip:Show()
end

function TacoSesh_OnAddonCompartmentLeave()
    if GameTooltip then GameTooltip:Hide() end
end

---------------------------------------------------------------------------
-- Lifecycle. db.tip is "pending" until a new player has been told how to use the windows.
---------------------------------------------------------------------------
-- Before this character gets a record: a player with none saved is new.
function Options:OnInit()
    if ns.db.tip == nil then
        ns.db.tip = next(ns.db.characters) == nil and "pending" or "done"
    end
end

function Options:OnWorld()
    self:Register()
    if ns.db.tip ~= "pending" or not C_Timer then return end
    C_Timer.After(TIP_DELAY, function()
        if ns.db.tip ~= "pending" then return end
        ns.db.tip = "done"
        ns.Print("Hover the live window for details, click it for History, and right-click it for options.")
    end)
end
