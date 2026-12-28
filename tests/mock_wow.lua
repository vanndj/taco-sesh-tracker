-- Minimal mock of the WoW API, just enough to load and exercise Taco Sesh Tracker.
-- ResetMock() rebuilds every global the addon touches, so each test starts clean.

local function newFrame(name, parent)
    mock.created = mock.created + 1
    local frame = { _parent = parent, _scripts = {}, _events = {}, _shown = true, _text = nil, _name = name, _enabled = true, _points = {}, _fontSize = 10 }
    setmetatable(frame, mock.FrameMeta)
    if type(parent) == "table" then -- children, for tests that walk a window
        local kids = rawget(parent, "_kids")
        if not kids then
            kids = {}
            rawset(parent, "_kids", kids)
        end
        kids[#kids + 1] = frame
    end
    return frame
end

function ResetMock()
    mock = {
        now = 1000,          -- GetTime()
        clock = 1700000000,  -- time()
        playerName = "Vann", surname = nil, realm = "Stormrage", class = "MAGE", level = 20, playerGUID = "Player-1",
        money = 0, xp = 0, xpMax = 1000, maxLevel = 60,
        inInstance = false, instanceType = "none", instanceName = nil,
        guids = {},          -- unit -> GUID for party/raid units
        -- Events the client forbids addons to register (12.0+). In game this raises
        -- ADDON_ACTION_FORBIDDEN asynchronously, so pcall can't catch it; we record it instead.
        forbiddenEvents = { COMBAT_LOG_EVENT_UNFILTERED = true, COMBAT_LOG_EVENT = true },
        forbidden = {},      -- forbidden events the addon tried to register
        secrets = {},        -- value -> true: values issecretvalue() reports as secret
        itemQuality = nil,   -- link -> quality for GetItemInfo
        missingEvents = {},  -- events the "client" does not know
        group = {},          -- list of { name = "X", realm = "Y" or nil }
        raid = false,
        instanceGroup = false, -- in an instance group (battleground, dungeon finder)
        away = false,        -- UnitIsAFK("player"); may be a mock.secret()
        frames = {},
        created = 0,         -- frames, textures and font strings made so far
        timers = {},
        tickers = {},
        printed = {},
        chatSent = {},
        tooltip = {},
        honor = nil,         -- { quantity =, maxQuantity = }, the honor currency; nil = unreadable
        pvpKills = 0,        -- honorable kills today
        killingBlows = nil,  -- lifetime killing blows on players (statistic 1487); nil = unreadable
        score = nil,         -- the player's own PVPScoreInfo on the battleground scoreboard
        rank = nil,          -- { level =, earned = } of the PvP rank track; 1,000 points per level
        factions = {},       -- id -> FactionData fields; standing is currentStanding
        factionRows = {},    -- ids shown in the reputation list (the rest are under collapsed headers)
        majorFactions = { [2800] = true },
        mapID = nil,         -- GetInstanceInfo()'s instanceID
        matchState = nil,    -- C_PvP.GetActiveMatchState(); nil = the API is missing
        matchDuration = nil, -- C_PvP.GetActiveMatchDuration(); nil = the API is missing
        winner = nil,        -- C_PvP.GetActiveMatchWinner(): 0 Horde, 1 Alliance
        side = 1,            -- GetBattlefieldArenaFaction()
        canRepair = false, repairCost = 0, -- at the open vendor
        itemPrice = nil,     -- link -> vendor price; nil = the client hasn't loaded the item
        itemBind = nil,      -- link -> bindType for GetItemInfo
        itemClass = nil,     -- link -> classID for GetItemInfo
        feign = false,
        faction = "Alliance",
        textures = {},       -- every path passed to SetTexture / SetHighlightTexture
        atlases = nil,       -- name -> { file, leftTexCoord, rightTexCoord, topTexCoord, bottomTexCoord }; nil = none known
        difficulty = 1,      -- GetInstanceInfo()'s difficultyID
        uiMap = nil,         -- C_Map.GetBestMapForUnit()
        maps = {},           -- C_Map.GetMapInfo(): map ID -> { name, mapType, parentMapID }
        zoneText = nil,      -- GetRealZoneText()
        subZone = "",        -- GetSubZoneText()
        dead = {},           -- unit -> what UnitIsDead() returns
        names = {},          -- unit -> name for units that aren't in the group
        players = {},        -- unit -> what UnitIsPlayer() and UnitPlayerControlled() return
        ghost = false,       -- the player is a ghost
        lootSources = {},    -- per loot slot, GetLootSourceInfo()'s GUID
        locks = {},          -- encounter ID -> true: C_RaidLocks says it is complete
        lockNames = {},      -- { name, killed } per encounter of the saved instance
        cursor = { 600, 500 },
        falling = false, swimming = false, flying = false, onTaxi = false, inVehicle = false,
        jumps = 0,           -- times the game's jump function ran
    }

    local Frame = {}
    mock.FrameMeta = {
        __index = function(t, k)
            local v = Frame[k]
            if v ~= nil then return v end
            -- Widget methods start with a capital: any other name is a field, nil until something sets it.
            if type(k) ~= "string" or not k:match("^%u") then return nil end
            return function() end -- any other widget method is a no-op
        end,
    }
    function Frame:SetScript(name, fn) self._scripts[name] = fn end
    function Frame:GetScript(name) return self._scripts[name] end
    -- As in game, GetScript returns a frame's own handler only, never what HookScript added.
    function Frame:HookScript(name, fn)
        self._hooks = self._hooks or {}
        self._hooks[name] = self._hooks[name] or {}
        table.insert(self._hooks[name], fn)
    end
    function Frame:RegisterEvent(event)
        if mock.missingEvents[event] then error("Attempt to register unknown event \"" .. event .. "\"") end
        if mock.forbiddenEvents[event] then table.insert(mock.forbidden, event); return end
        self._events[event] = true
    end
    function Frame:UnregisterEvent(event) self._events[event] = nil end
    function Frame:Show()
        local wasShown = self._shown
        self._shown = true
        if not wasShown and self._scripts.OnShow then self._scripts.OnShow(self) end
    end
    function Frame:Hide()
        local wasShown = self._shown
        self._shown = false
        if wasShown and self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function Frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function Frame:IsShown() return self._shown end
    function Frame:IsVisible()
        local parent = rawget(self, "_parent")
        return self._shown and (parent == nil or parent:IsVisible())
    end
    function Frame:SetText(text)
        self._text = text
        if self._scripts.OnTextChanged then self._scripts.OnTextChanged(self, false) end
    end
    function Frame:SetAutoFocus(on) self._autoFocus = not not on end
    function Frame:SetMaxLetters(n) self._maxLetters = n end
    function Frame:SetFocus() self._focus = true end
    function Frame:ClearFocus()
        local had = rawget(self, "_focus")
        self._focus = false
        if had and self._scripts.OnEditFocusLost then self._scripts.OnEditFocusLost(self) end
    end
    function Frame:HasFocus() return rawget(self, "_focus") == true end
    function Frame:GetText() return self._text end
    -- As in the game, the highlight stays when the focus goes. (0, 0) removes it.
    function Frame:SetCursorPosition(at) self._cursor = at end
    function Frame:HighlightText(from, to) self._highlighted = not (from == 0 and to == 0) end
    function Frame:SetFormattedText(fmt, ...) self._text = string.format(fmt, ...) end
    function Frame:Enable() self._enabled = true end
    function Frame:Disable() self._enabled = false end
    function Frame:IsEnabled() return self._enabled end
    function Frame:SetEnabled(e) self._enabled = not not e end
    function Frame:SetTexture(path) self._texture, self._atlas = path, nil; table.insert(mock.textures, path) end
    function Frame:SetAtlas(atlas) self._atlas, self._texture = atlas, nil end
    function Frame:CreateMaskTexture() return newFrame(nil, self) end
    function Frame:AddMaskTexture(mask) self._mask = mask end
    function Frame:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a } end
    function Frame:GetTextColor()
        return unpack(rawget(self, "_textColor") or { 1, 1, 1, 1 })
    end
    function Frame:SetJustifyH(j) self._justify = j end
    function Frame:GetJustifyH() return rawget(self, "_justify") end
    function Frame:SetVertexColor(r, g, b, a) self._vertex = { r, g, b, a } end
    function Frame:SetBlendMode(mode) self._blend = mode end
    function Frame:SetDrawLayer(layer, sub) self._layer, self._sub = layer, sub end
    function Frame:SetClampRectInsets(l, r, t, b) self._clampInsets = { l, r, t, b } end
    function Frame:SetHitRectInsets(l, r, t, b) self._hitInsets = { l, r, t, b } end
    function Frame:IsMouseOver() return rawget(self, "_over") == true end -- set by tests
    function Frame:SetHighlightTexture(path) table.insert(mock.textures, path) end
    function Frame:CreateFontString(name, layer, template)
        local fs = newFrame(name, self)
        fs._template = template
        return fs
    end
    -- As in the game, a face given by SetFont stays through SetFontObject.
    function Frame:SetFontObject(font) self._fontObject = font end
    function Frame:SetBackdrop(backdrop) self._backdrop = backdrop end
    function Frame:SetBackdropColor(r, g, b, a) self._backdropColor = { r, g, b, a } end
    function Frame:SetBackdropBorderColor(r, g, b, a) self._backdropBorder = { r, g, b, a } end
    function Frame:SetStatusBarTexture(path) self._barTexture = path end
    function Frame:SetTexCoord(...) self._texCoord = { ... } end
    function Frame:CreateTexture() return newFrame(nil, self) end
    function Frame:SetColorTexture(r, g, b, a) self._color, self._texture, self._atlas = { r, g, b, a }, nil, nil end
    -- The modern form: an orientation and two colors, the first at the bottom (or left).
    function Frame:SetGradient(orientation, from, to) self._gradient = { orientation, from, to } end
    function Frame:SetAlpha(a) self._alpha = a end
    function Frame:GetAlpha() return self._alpha or 1 end
    function Frame:SetStatusBarColor(r, g, b) self._color = { r, g, b } end
    function Frame:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
    function Frame:SetValue(v) self._value = v end
    function Frame:SetHeight(h) self._height = h end
    function Frame:ClearAllPoints() self._points = {} end
    function Frame:SetPoint(...) table.insert(self._points, { ... }) end
    function Frame:SetWidth(w) self._width = w end
    function Frame:SetSize(w, h) self._width, self._height = w, h end
    function Frame:EnableMouse(on) self._mouse = not not on end
    function Frame:SetFrameStrata(strata) self._strata = strata end
    function Frame:SetClampedToScreen(on) self._clamped = not not on end
    function Frame:GetBottom() return rawget(self, "_bottom") end -- nil until a test places the frame
    function Frame:IsTruncated()
        local width = rawget(self, "_width") or 0
        return width > 0 and self:GetStringWidth() > width
    end
    -- Roughly 5.5 px a character and 12 px a line for the small font; icons count as 12 px.
    function Frame:GetFont() return self._fontFile or "font.ttf", self._fontSize, "" end
    function Frame:SetFont(file, size, flags) self._fontFile, self._fontSize, self._fontFlags = file, size, flags end
    function Frame:GetStringWidth()
        local plain = tostring(self._text or ""):gsub("|T.-|t", "xx"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return #plain:gsub("—", "-") * 0.55 * self._fontSize
    end
    function Frame:GetStringHeight()
        local _, breaks = tostring(self._text or ""):gsub("\n", "")
        return (breaks + 1) * 12
    end
    function Frame:GetWidth() return 140 end
    function Frame:GetHeight() return 140 end
    function Frame:GetCenter() return 500, 500 end
    function Frame:GetEffectiveScale() return 1 end
    function Frame:SetScale(s) self._scale = s end
    function Frame:GetScale() return rawget(self, "_scale") or 1 end
    function Frame:GetLeft() return rawget(self, "_left") end -- set by tests
    function Frame:GetTop() return rawget(self, "_top") end
    function Frame:GetPoint()
        local p = self._points and self._points[1]
        if p and type(p[4]) == "number" then return p[1], p[2], p[3], p[4], p[5] end
        return "CENTER", nil, "CENTER", 0, 0
    end
    function Frame:GetName() return self._name end
    function Frame:Click(button)
        if not self._enabled then return end -- a disabled button ignores clicks
        if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton") end
    end

    _G.CreateFrame = function(_, name, parent)
        local f = newFrame(name, parent)
        table.insert(mock.frames, f)
        if name then _G[name] = f end
        return f
    end
    _G.C_Texture = {
        GetAtlasInfo = function(name) return mock.atlases and mock.atlases[name] or nil end,
    }
    _G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    _G.UIParent = newFrame("UIParent")
    _G.Minimap = newFrame("Minimap")
    _G.GameTooltip = newFrame("GameTooltip")
    function GameTooltip:AddLine(text) table.insert(mock.tooltip, tostring(text)) end
    function GameTooltip:AddDoubleLine(a, b) table.insert(mock.tooltip, tostring(a) .. " " .. tostring(b)) end
    function GameTooltip:ClearLines() mock.tooltip = {} end
    function GameTooltip:SetOwner(owner) self._owner, self._shown, mock.tooltip = owner, false, {} end
    function GameTooltip:IsOwned(frame) return self._owner == frame and self._shown end
    function GameTooltip:SetHyperlink(link) table.insert(mock.tooltip, "item " .. link) end
    GameTooltip:Hide()
    _G.UISpecialFrames = {}
    _G.BackdropTemplateMixin = {}
    _G.RAID_CLASS_COLORS = {
        HUNTER = { r = 0.67, g = 0.83, b = 0.45 },
        MAGE = { r = 0.25, g = 0.78, b = 0.92 },
    }
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(mock.printed, msg) end }
    _G.SlashCmdList = {}
    _G.hash_SlashCmdList = {}
    for k in pairs(_G) do -- commands an earlier test registered
        if type(k) == "string" and k:find("^SLASH_") then _G[k] = nil end
    end
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_Show = nil
    _G.EasyMenu = nil
    _G.TacoSeshDB = nil
    _G.Auctionator = nil

    _G.LOOT_ITEM_SELF = "You receive loot: %s."
    _G.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
    _G.LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
    _G.LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."

    _G.GetTime = function() return mock.now end
    _G.time = function(t) return t and os.time(t) or mock.clock end
    _G.date = os.date

    _G.UNKNOWNOBJECT = "Unknown"
    _G.UnitName = function(unit)
        if unit == "player" then return mock.playerName end
        local idx = tonumber(unit:match("^party(%d+)$") or unit:match("^raid(%d+)$"))
        local m = idx and mock.group[idx]
        if m then return m.name, m.realm end
        return mock.names[unit]
    end
    _G.UnitNameUnmodified = function(unit) -- first name and surname
        if unit == "player" then return mock.playerName, mock.surname end
        return _G.UnitName(unit)
    end
    _G.UnitClass = function() return "Mage", mock.class end
    _G.UnitLevel = function() return mock.level end
    _G.GetRealmName = function() return mock.realm end
    _G.GetNormalizedRealmName = function() return (mock.realm:gsub("[%s%-]", "")) end
    _G.UnitGUID = function(unit)
        if unit == "player" then return mock.playerGUID end
        if unit == "pet" then return mock.petGUID end
        return mock.guids[unit]
    end

    _G.GetMoney = function() return mock.money end
    _G.UnitXP = function() return mock.xp end
    _G.UnitXPMax = function() return mock.xpMax end
    _G.GetMaxPlayerLevel = function() return mock.maxLevel end
    _G.IsInInstance = function() return mock.inInstance, mock.instanceType end
    _G.GetInstanceInfo = function()
        if not mock.inInstance then return nil end
        return mock.instanceName, mock.instanceType, mock.difficulty, "", 0, 0, false, mock.mapID
    end
    _G.UnitFactionGroup = function() return mock.faction end

    -- Font objects, and the game's menu. Blizzard_Menu/Compositor.lua hands menu initializers
    -- pooled frames and font strings that refuse some methods.
    local function fontObject(file, size, flags, color)
        local o = { file = file, size = size, flags = flags, color = color }
        function o:GetFont() return self.file, self.size, self.flags end
        function o:SetFont(f, s, fl) self.file, self.size, self.flags = f, s, fl end
        function o:CopyFontObject(from) self.file, self.size, self.flags, self.color = from.file, from.size, from.flags, from.color end
        return o
    end
    for i = 1, 9 do _G["TacoSeshMenuFont" .. i] = nil end
    _G.GameFontHighlight = nil
    mock.fonts = {} -- font objects the addon made
    _G.CreateFont = function(name)
        local o = fontObject()
        o.name, _G[name] = name, o
        table.insert(mock.fonts, o)
        return o
    end
    -- As in the game, a banned method is reported when it is looked up (Index) and again when
    -- the stand-in it gives back is called (Call). Neither stops the caller.
    mock.disallowed = {} -- every report
    local function report(key, how)
        table.insert(mock.disallowed, "Use of function '" .. key .. "' is disallowed" .. how)
    end
    local function ban(region, ...)
        local banned = {}
        for _, method in ipairs({ ... }) do banned[method] = true end
        return setmetatable(region, { __index = function(_, key)
            if not banned[key] then return nil end
            report(key, ". (Index)")
            return function() report(key, " (Call).") end
        end })
    end
    local function menuFontString()
        local fs = { fontCalls = 0 }
        function fs:SetFontObject(o) -- takes the object's color and alignment too
            self.fontCalls, self.object = self.fontCalls + 1, o
            self.color, self.justify = o.color or { 1, 1, 1, 1 }, "CENTER"
        end
        function fs:GetFontObject() return self.object end
        function fs:GetFont() return self.object:GetFont() end
        function fs:SetTextColor(r, g, b, a) self.color = { r, g, b, a } end
        function fs:GetTextColor() return unpack(self.color) end
        function fs:SetJustifyH(j) self.justify = j end
        function fs:GetJustifyH() return self.justify end
        function fs:GetText() return self.text end
        function fs:SetTextToFit(text) self.text, self.fitted = text, self:GetFont() end
        return ban(fs, "SetFont")
    end
    -- Installs MenuUtil. After CreateContextMenu, `entries` holds every title, button and radio as
    -- { text, frame, initializers, resetters }, shown, submenus included. close() ends the menu.
    function mock.installMenu()
        _G.GameFontHighlight = fontObject("menu.ttf", 12, "", { 1, 1, 1, 1 })
        local menu = { entries = {} }
        local function describe(text, title)
            local d = { text = text, title = title, initializers = {}, resetters = {} }
            function d:AddInitializer(fn) table.insert(self.initializers, fn) end
            function d:AddResetter(fn) table.insert(self.resetters, fn) end
            function d:CreateButton(t) return describe(t) end
            function d:CreateRadio(t) return describe(t) end
            function d:SetEnabled(on) self.enabled = on end
            table.insert(menu.entries, d)
            return d
        end
        _G.MenuUtil = { CreateContextMenu = function(_, build)
            menu.entries = {}
            local root = { CreateTitle = function(_, t) return describe(t, true) end,
                CreateButton = function(_, t) return describe(t) end }
            build(nil, root)
            for _, d in ipairs(menu.entries) do
                local fs = menuFontString()
                fs:SetFontObject(_G.GameFontHighlight)
                fs:SetJustifyH("LEFT")
                if d.title then fs:SetTextColor(1, 0.82, 0, 1) end
                if d.enabled == false then fs:SetTextColor(0.5, 0.5, 0.5, 1) end
                fs:SetTextToFit(d.text)
                fs.fontCalls = 0
                d.frame = ban({ fontString = fs }, "SetForbidden", "CreateTexture", "CreateMaskTexture",
                    "CreateFontString", "CreateAnimationGroup", "CreateLine")
                for _, init in ipairs(d.initializers) do init(d.frame) end
            end
        end }
        function menu.close()
            for _, d in ipairs(menu.entries) do
                for _, reset in ipairs(d.resetters) do reset(d.frame) end
            end
        end
        return menu
    end

    _G.C_CurrencyInfo = {
        GetCurrencyInfo = function(id) return id == 1792 and mock.honor or nil end,
    }
    _G.GetPVPSessionStats = function() return mock.pvpKills, 0 end
    _G.GetAchievementCriteriaInfoByID = function(id, criteria)
        if id ~= 1487 or criteria ~= 0 or not mock.killingBlows then error("Usage: criteria not found") end
        return "Total Killing Blows", 0, false, mock.killingBlows
    end
    _G.C_MajorFactions = {
        GetMajorFactionProgressionInfo = function(id)
            if id ~= 2800 or not mock.rank then return nil end
            return { renownLevel = mock.rank.level, renownReputationEarned = mock.rank.earned }
        end,
        GetTotalReputationForRenownLevel = function(_, level) return level * 1000 end,
    }
    local function factionData(id)
        local f = mock.factions[id]
        if not f then return nil end
        return {
            factionID = id, name = f.name, reaction = f.reaction or 4, currentStanding = f.standing,
            currentReactionThreshold = f.low or 0, nextReactionThreshold = f.high or 3000,
            isHeader = f.isHeader or false, isHeaderWithRep = f.isHeaderWithRep or false,
        }
    end
    _G.C_Reputation = {
        GetNumFactions = function() return #mock.factionRows end,
        GetFactionDataByIndex = function(i) return factionData(mock.factionRows[i]) end,
        GetFactionDataByID = factionData,
        IsMajorFaction = function(id) return mock.majorFactions[id] == true end,
        ExpandFactionHeader = function() error("the addon must not expand headers") end,
        CollapseFactionHeader = function() error("the addon must not collapse headers") end,
        ExpandAllFactionHeaders = function() error("the addon must not expand headers") end,
        CollapseAllFactionHeaders = function() error("the addon must not collapse headers") end,
    }
    for i, label in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }) do
        _G["FACTION_STANDING_LABEL" .. i] = label
    end
    _G.FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
    _G.FACTION_STANDING_DECREASED = "Reputation with %s decreased by %d."
    _G.FACTION_STANDING_INCREASED_ACCOUNT_WIDE = "Your Account's reputation with %s increased by %d."
    _G.FACTION_STANDING_DECREASED_ACCOUNT_WIDE = "Your Account's reputation with %s decreased by %d."
    _G.FACTION_BAR_COLORS = {}
    for i = 1, 8 do _G.FACTION_BAR_COLORS[i] = { r = i / 10, g = 0.5, b = 0.1 } end

    _G.C_PvP = {
        GetActiveMatchState = function() return mock.matchState end,
        GetActiveMatchDuration = function() return mock.matchDuration end,
        IsMatchComplete = function() return mock.matchState == 5 end,
        GetActiveMatchWinner = function() return mock.winner end,
        GetScoreInfoByPlayerGuid = function(guid) return guid == "Player-1" and mock.score or nil end,
    }
    _G.MenuUtil = nil

    -- The game's settings system, as far as the addon's page uses it.
    local page = { byVariable = {}, initializers = {}, headers = {}, notified = {}, opened = {} }
    mock.settings = page
    mock.combat = false
    mock.ctrl, mock.meta = false, false
    _G.IsControlKeyDown = function() return mock.ctrl end
    _G.IsMetaKeyDown = function() return mock.meta end
    _G.InCombatLockdown = function() return mock.combat end
    local function initializer(fields)
        fields.data = fields.data or {}
        table.insert(page.initializers, fields)
        return fields
    end
    _G.CreateSettingsListSectionHeaderInitializer = function(name) return { header = name } end
    _G.CreateSettingsButtonInitializer = function(name, buttonText, click, tooltip, searchable)
        assert(searchable ~= nil, "the game asks for the search tag flag")
        return { name = name, buttonText = buttonText, click = click, tooltip = tooltip }
    end
    _G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    _G.Settings = {
        VarType = { Boolean = "boolean", Number = "number", String = "string" },
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return 77 end }
            page.category = category
            local layout = { AddInitializer = function(_, init)
                if init.header then table.insert(page.headers, init.header) end
                table.insert(page.initializers, init)
            end }
            return category, layout
        end,
        RegisterAddOnCategory = function(category) page.registered = category end,
        RegisterProxySetting = function(_, variable, varType, name, default, get, set)
            assert(type(default) == varType, "default of the wrong type for " .. variable)
            assert(not page.byVariable[variable], "registered twice: " .. variable)
            local s = { variable = variable, name = name, default = default, varType = varType }
            function s:GetValue() return get() end
            function s:SetValue(value) -- as ApplyValue: written only when it differs
                assert(type(value) == varType, "value of the wrong type for " .. variable)
                if get() ~= value then set(value) end
            end
            page.byVariable[variable] = s
            return s
        end,
        CreateCheckbox = function(_, s, tooltip) return initializer({ setting = s, tooltip = tooltip }) end,
        CreateSliderOptions = function(lo, hi, step)
            return { minValue = lo, maxValue = hi, steps = (hi - lo) / step, SetLabelFormatter = function() end }
        end,
        CreateSlider = function(_, s, options, tooltip)
            return initializer({ setting = s, options = options, tooltip = tooltip })
        end,
        CreateDropdown = function(_, s, options, tooltip)
            return initializer({ setting = s, options = options, tooltip = tooltip })
        end,
        CreateControlTextContainer = function()
            local data = {}
            return { Add = function(_, value, label) table.insert(data, { value = value, label = label }) end,
                GetData = function() return data end }
        end,
        NotifyUpdate = function(variable) -- the game reads the setting again
            page.notified[variable] = true
            local s = page.byVariable[variable]
            if s then s:GetValue() end
        end,
        OpenToCategory = function(id) table.insert(page.opened, id) end,
    }
    -- A secret value that raises an error when it is used, as in the game. Only == can't be caught.
    function mock.secret()
        local function refuse() error("a secret value was used", 2) end
        local v = setmetatable({}, { __index = refuse, __newindex = refuse, __call = refuse, __concat = refuse,
            __lt = refuse, __le = refuse, __add = refuse, __sub = refuse, __mul = refuse, __div = refuse,
            __unm = refuse, __tostring = refuse })
        mock.secrets[v] = true
        return v
    end
    _G.issecretvalue = function(v) return v ~= nil and mock.secrets[v] == true end
    _G.UnitIsAFK = function(unit) return unit == "player" and mock.away end
    _G.MARKED_AFK = "You are now Away."
    _G.MARKED_AFK_MESSAGE = "You are now Away: %s"
    _G.CLEARED_AFK = "You are no longer Away."
    _G.GetItemInfo = nil -- the client only has the C_Item version
    _G.C_Item = _G.C_Item or {}
    _G.C_Item.GetItemInfo = function(link)
        return nil, nil, mock.itemQuality and mock.itemQuality[link], nil, nil, nil, nil, nil, nil, nil,
            mock.itemPrice and mock.itemPrice[link], mock.itemClass and mock.itemClass[link], nil,
            mock.itemBind and mock.itemBind[link]
    end
    _G.GetBattlefieldArenaFaction = function() return mock.side end
    _G.CanMerchantRepair = function() return mock.canRepair end
    _G.GetRepairAllCost = function() return mock.repairCost, true end
    _G.RepairAllItems = function() end
    _G.UnitIsFeignDeath = function() return mock.feign end

    _G.LE_PARTY_CATEGORY_INSTANCE = 2
    _G.IsInGroup = function(category)
        if category == 2 then return mock.instanceGroup end
        return #mock.group > 0
    end
    _G.IsInRaid = function(category)
        if category == 2 then return mock.instanceGroup and mock.raid end
        return mock.raid
    end
    _G.LE_PARTY_CATEGORY_HOME = 1
    _G.IsInGuild = function() return mock.guild == true end
    _G.GetNumGroupMembers = function() return #mock.group > 0 and #mock.group + 1 or 0 end
    _G.GetCursorPosition = function() return mock.cursor[1], mock.cursor[2] end

    _G.C_Map = {
        GetBestMapForUnit = function() return mock.uiMap end,
        GetMapInfo = function(id)
            local m = mock.maps[id]
            return m and { mapID = id, name = m[1], mapType = m[2], parentMapID = m[3] } or nil
        end,
    }
    _G.GetRealZoneText = function() return mock.zoneText end
    _G.GetSubZoneText = function() return mock.subZone end
    _G.UnitExists = function(unit) return mock.guids[unit] ~= nil end
    _G.UnitIsDead = function(unit)
        if mock.dead[unit] == nil then return false end
        return mock.dead[unit]
    end
    _G.UnitIsPlayer = function(unit) return mock.players[unit] or false end
    _G.UnitPlayerControlled = _G.UnitIsPlayer
    _G.UnitIsGhost = function() return mock.ghost end
    _G.GetNumLootItems = function() return #mock.lootSources end
    _G.GetLootSourceInfo = function(slot) return mock.lootSources[slot], 1 end
    _G.C_RaidLocks = {
        IsEncounterComplete = function(map, encounter, difficulty)
            assert(type(map) == "number" and type(encounter) == "number" and type(difficulty) == "number")
            return mock.locks[encounter] == true
        end,
    }
    _G.GetInstanceLockTimeRemaining = function() return 0, false, #mock.lockNames, 0 end
    _G.GetInstanceLockTimeRemainingEncounter = function(i)
        return mock.lockNames[i][1], "", mock.lockNames[i][2], false
    end
    _G.RequestRaidInfo = function() mock.raidInfoRequests = (mock.raidInfoRequests or 0) + 1 end
    _G.INSTANCE_RESET_SUCCESS = "%s has been reset."
    _G.COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
    _G.COMBATLOG_XPGAIN_FIRSTPERSON_GROUP = "%s dies, you gain %d experience. (+%d group bonus)"
    _G.COMBATLOG_XPGAIN_EXHAUSTION1 = "%s dies, you gain %d experience. (%s exp %s bonus)"

    -- Jumping. hooksecurefunc runs the hook after the original, as in game.
    _G.JumpOrAscendStart = function() mock.jumps = mock.jumps + 1 end
    mock.jumpBase = _G.JumpOrAscendStart
    _G.hooksecurefunc = function(a, b, c)
        local t, name, hook = _G, a, b
        if type(a) == "table" then t, name, hook = a, b, c end
        local original = t[name]
        t[name] = function(...)
            local r = { original(...) }
            hook(...)
            return unpack(r)
        end
    end
    _G.IsFalling = function() return mock.falling end
    _G.IsSwimming = function() return mock.swimming end
    _G.IsFlying = function() return mock.flying end
    _G.UnitOnTaxi = function(unit) return unit == "player" and mock.onTaxi end
    _G.UnitInVehicle = function(unit) return unit == "player" and mock.inVehicle end

    _G.C_Timer = {
        After = function(sec, fn) table.insert(mock.timers, { at = mock.now + sec, fn = fn }) end,
        NewTicker = function(sec, fn)
            local t = { interval = sec, fn = fn, cancelled = false, next = mock.now + sec }
            function t:Cancel() self.cancelled = true end
            table.insert(mock.tickers, t)
            return t
        end,
    }
    _G.C_ChatInfo = {
        SendChatMessage = function(msg, chatType, lang, target)
            table.insert(mock.chatSent, { msg = msg, chatType = chatType, target = target })
        end,
    }
end

-- Fire a game event at every frame registered for it.
function FireEvent(event, ...)
    for _, f in ipairs(mock.frames) do
        if f._events[event] and f._scripts.OnEvent then
            f._scripts.OnEvent(f, event, ...)
        end
    end
end

-- Move both clocks forward together.
local function advanceClocks(seconds)
    mock.now = mock.now + seconds
    mock.clock = mock.clock + seconds
end

-- Advance time by `seconds`, stepping to each due C_Timer.After callback and ticker
-- in order so they run at the time they would have in game.
-- `noTickers` skips tickers and timers entirely (used while logged out).
function Tick(seconds, noTickers)
    local target = mock.now + seconds
    if noTickers then
        advanceClocks(seconds)
        return
    end
    while true do
        local soonest, kind, item, idx = nil, nil, nil, nil
        for i, t in ipairs(mock.timers) do
            if t.at <= target and (not soonest or t.at < soonest) then
                soonest, kind, item, idx = t.at, "timer", t, i
            end
        end
        for _, t in ipairs(mock.tickers) do
            if not t.cancelled and t.next <= target and (not soonest or t.next < soonest) then
                soonest, kind, item = t.next, "ticker", t
            end
        end
        if not soonest then break end
        if soonest > mock.now then advanceClocks(soonest - mock.now) end
        if kind == "timer" then
            table.remove(mock.timers, idx)
            item.fn()
        else
            item.next = item.next + item.interval
            item.fn(item)
        end
    end
    if target > mock.now then advanceClocks(target - mock.now) end
end
