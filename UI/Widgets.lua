-- Taco Sesh Tracker: small building blocks for the history window: flat colors, text, buttons,
-- tooltips, menus and scrolling lists. Everything is positioned from a frame's top left corner.
-- Colors and fonts are theme paths (ThemeManager.lua), such as "text.muted" and "small".
local _, ns = ...
local W = {}
ns.Widgets = W
local Theme = ns.Theme

-- The icon of a stat (chrome.icons); honor uses the player's banner (Format.PvPIcon).
function W.Icon(key)
    return Theme:String("chrome.icons." .. key)
end

-- Frames that take the mouse would block dragging the window (W.window) by them.
function W.PassDrag(frame)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() W.window:StartMoving() end)
    frame:SetScript("OnDragStop", function() W.window:StopMovingOrSizing() end)
end

function W.Place(region, x, y, width, height)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", x, -y)
    if width then region:SetSize(width, height) end
    return region
end

-- A flat color from the theme. Layers: "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY", and
-- "HIGHLIGHT", which the game shows only while the mouse is over the button.
function W.Solid(parent, layer, color, sublevel)
    return Theme:Texture(parent:CreateTexture(nil, layer, nil, sublevel or 0), color)
end

local function fill(texture, inset, bottom)
    texture:SetPoint("TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", -inset, bottom or inset)
    return texture
end

-- A 1-unit border with a fill. Returns both textures.
function W.Box(parent, fillColor, borderColor, bottom)
    return fill(W.Solid(parent, "BACKGROUND", fillColor, 1), 1, bottom), fill(W.Solid(parent, "BACKGROUND", borderColor), 0)
end

function W.Highlight(parent, color, inset, bottom)
    return fill(W.Solid(parent, "HIGHLIGHT", color), inset or 0, bottom)
end

---------------------------------------------------------------------------
-- Text. The player may have swapped the fonts, so every text gets a width and is cut off there.
---------------------------------------------------------------------------
-- `font` is a key of text.fonts, `color` a theme path.
function W.Text(parent, font, color, justify)
    local fs = Theme:FontString(parent, "OVERLAY", font)
    if color then Theme:TextColor(fs, color) end
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Sets the text and makes it as wide as it needs to be, up to `max`. Returns the width.
function W.Fit(fs, text, max)
    fs:SetWidth(0)
    fs:SetText(text)
    local width = math.max(1, math.min(max, math.ceil(fs:GetStringWidth() or 0) + 2))
    fs:SetWidth(width)
    return width
end

-- Sets the text make(name) where it can be `max` wide. When it is wider, it is made with `short`
-- instead, cut as far as that takes but not to fewer than 6 characters, and the full text is returned.
function W.FitName(fs, make, name, short, max)
    local full = make(name)
    fs:SetWidth(0)
    fs:SetText(full)
    if (fs:GetStringWidth() or 0) <= max then
        fs:SetWidth(max)
        return nil
    end
    local cut, length = short, 0
    for _ in short:gmatch("[^\128-\191]") do length = length + 1 end
    fs:SetText(make(short))
    while fs:GetStringWidth() > max and length > 6 do
        cut, length = cut:gsub("[^\128-\191][\128-\191]*$", ""), length - 1
        fs:SetText(make(cut:gsub("%s+$", "") .. "..."))
    end
    fs:SetWidth(max)
    return full
end

function W.IsCut(fs)
    return fs.IsTruncated ~= nil and fs:IsTruncated() == true
end

function W.SetSize(fs, size)
    Theme:FontSize(fs, size)
end

-- A small solid triangle pointing "up", "down", "left" or "right": 2n long and n deep.
function W.Triangle(parent, way, n, color)
    local f = CreateFrame("Frame", nil, parent)
    local flat = way == "up" or way == "down"
    f:SetSize(flat and 2 * n or n, flat and n or 2 * n)
    for i = 1, n do
        local strip = W.Solid(f, "OVERLAY", color or "controls.arrow")
        local at = (way == "up" or way == "left") and i or n + 1 - i -- half its length
        if flat then
            W.Place(strip, n - at, i - 1, 2 * at, 1)
        else
            W.Place(strip, i - 1, n - at, 1, 2 * at)
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Tooltips. `tip(frame)` returns the lines, or nil and an item link, or nothing for no tooltip.
---------------------------------------------------------------------------
local hovered, shownLink

local function showTip(frame)
    if not GameTooltip then return end
    local lines, link = frame.tip(frame)
    if link and link == shownLink and GameTooltip:IsOwned(frame) then return end
    shownLink = link
    if not lines and not link then
        if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
        return
    end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    if link then
        pcall(GameTooltip.SetHyperlink, GameTooltip, link)
    else
        local r, g, b = Theme:Color("text.tipTitle")
        GameTooltip:AddLine(lines[1], r, g, b)
        r, g, b = Theme:Color("text.tipLine")
        for i = 2, #lines do GameTooltip:AddLine(lines[i], r, g, b, true) end
    end
    GameTooltip:Show()
end

local function hideTip(frame)
    hovered = nil
    if GameTooltip and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end

-- `onHover(frame, isOver)` is optional.
function W.Tooltip(frame, tip, onHover)
    frame.tip = tip
    frame:SetScript("OnEnter", function(self)
        hovered = self
        if onHover then onHover(self, true) end
        showTip(self)
    end)
    frame:SetScript("OnLeave", function(self)
        if onHover then onHover(self, false) end
        hideTip(self)
    end)
end

-- Brings an open tooltip up to date after the window was redrawn under the mouse.
function W.RefreshTooltip()
    if not hovered then return end
    if hovered:IsVisible() then showTip(hovered) else hideTip(hovered) end
end

---------------------------------------------------------------------------
-- Buttons and menus
---------------------------------------------------------------------------
-- A boxed button with a centered label.
function W.Button(parent, width, height, text, fillColor, borderColor, font)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.fill, b.border = W.Box(b, fillColor, borderColor)
    b.plain = { b.fill, b.border } -- what the theme's art for the button covers (see W.Face)
    W.Highlight(b, "controls.highlight", 1)
    b.label = W.Text(b, font or "body", nil, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetWidth(width - 4)
    b.label:SetText(text)
    return b
end

-- A button that does something, as opposed to one that switches or picks. W.DrawAction skins it.
function W.Action(parent, width, height, text, onClick, font)
    local b = W.Button(parent, width, height, text, "controls.actionFill", "controls.actionBorder", font or "small")
    Theme:TextColor(b.label, "text.value")
    b:SetScript("OnClick", onClick)
    return b
end

function W.DrawAction(b, off)
    b:SetEnabled(not off)
    local art = W.Face(b, off and "controls.artButtonOff" or "controls.artButton")
    b:SetAlpha((art or not off) and 1 or Theme:Number("controls.disabledAlpha", 1))
end

-- The thumb of a scroll bar: `onDrag(dx, dy)` gets how far it was dragged from where it was grabbed, right and
-- up being positive, and `onGrab` is called first. It can be grabbed a little beside it too.
function W.Thumb(parent, onGrab, onDrag)
    local thumb = CreateFrame("Button", nil, parent)
    W.Solid(thumb, "ARTWORK", "controls.scrollThumb"):SetAllPoints()
    W.Highlight(thumb, "controls.arrow")
    thumb:SetHitRectInsets(-6, -6, -6, -6)
    local x, y
    local function stop() thumb:SetScript("OnUpdate", nil) end
    local function at()
        local scale = thumb:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        return cx / scale, cy / scale
    end
    thumb:SetScript("OnMouseDown", function(_, button)
        if button and button ~= "LeftButton" then return end
        x, y = at()
        onGrab()
        thumb:SetScript("OnUpdate", function()
            -- Released outside the window, the button's own event may not come.
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return stop() end
            local nx, ny = at()
            onDrag(nx - x, ny - y)
        end)
    end)
    thumb:SetScript("OnMouseUp", stop)
    thumb:SetScript("OnHide", stop)
    return thumb
end

-- A button that opens a menu: its label on the left and a triangle on the right. `full` on it is the
-- whole text when the label is a shortened one.
function W.Dropdown(parent, width, onClick)
    local b = W.Button(parent, width, 22, "", "controls.dropdownFill", "controls.dropdownBorder")
    b.label:SetJustifyH("LEFT")
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.triangle = W.Triangle(b, "down", 4)
    b.triangle:SetPoint("RIGHT", -8, 0)
    W.Tooltip(b, function(self) return self.full and { self.full } or W.IsCut(self.label) and { self.label:GetText() } or nil end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Draws a button in the theme's art at `path`, with its fill and border (and `extra` regions, such
-- as a triangle) stepping aside, and colors its label by the art. Returns the art, or nil when
-- the theme has none and the button looks plain. Call it again whenever the state changes: a label
-- the art colored gets its own color back when the art has none.
function W.Face(b, path, extra)
    local plain = b.plain or {}
    b.plain = plain
    for _, region in ipairs(extra or {}) do
        local known = false
        for _, r in ipairs(plain) do known = known or r == region end
        if not known then plain[#plain + 1] = region end
    end
    local art = Theme:Skin(b, "face", path, plain)
    local label = b.label
    local r, g, bl, a
    if art then r, g, bl, a = Theme.RGBA(art.label) end
    if r ~= nil then
        if not b.faced then b.ownColor = { label:GetTextColor() } end
        b.faced = true
        label:SetTextColor(r, g, bl, a)
    elseif b.faced then
        b.faced = nil
        if not Theme:RestoreTextColor(label) and b.ownColor and #b.ownColor > 0 then label:SetTextColor(unpack(b.ownColor)) end
    end
    return art
end

-- Font objects for menu text, one per file and starting font object. The game's menu lends out pooled
-- font strings that refuse SetFont, so the file is set on an object of our own instead.
local menuFonts, menuFontCount = {}, 0
local function menuFontObject(file, object)
    local _, size, flags = object:GetFont()
    local key = string.format("%s|%s|%s|%s", file, tostring(object), tostring(size), tostring(flags))
    local font = menuFonts[key]
    if not font then
        menuFontCount = menuFontCount + 1
        font = CreateFont("TacoSeshMenuFont" .. menuFontCount)
        font:CopyFontObject(object) -- shadow and color; the object has a font even if the file fails
        font:SetFont(file, size or 12, flags or "")
        menuFonts[key] = font
    end
    return font
end

-- Draws a menu entry in the theme's font file, if it has one, and gives the pooled text its
-- own font object back when the menu closes. `entry` is a MenuUtil element description.
function W.MenuFont(entry)
    local file = Theme:FontFile("body")
    if not (file and CreateFont and entry and entry.AddInitializer and entry.AddResetter) then return end
    local object
    entry:AddInitializer(function(frame)
        local fs = frame.fontString
        object = fs and fs:GetFontObject()
        if not object then return end
        -- A font object brings its own color and alignment; the entry keeps the menu's.
        local r, g, b, a = fs:GetTextColor()
        local justify = fs:GetJustifyH()
        fs:SetFontObject(menuFontObject(file, object))
        fs:SetTextColor(r, g, b, a)
        fs:SetJustifyH(justify)
        if fs.SetTextToFit then fs:SetTextToFit(fs:GetText()) end
    end)
    entry:AddResetter(function(frame)
        local fs = frame.fontString
        if fs and object then fs:SetFontObject(object) end
    end)
end

-- items: { text, func, on } where `on` marks the current one, or { text, title = true } for a heading.
function W.Menu(owner, items, frameName)
    if #items == 0 then return end
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            if root.SetScrollMode then root:SetScrollMode(400) end
            for _, item in ipairs(items) do
                if item.title then
                    W.MenuFont(root:CreateTitle(item.text))
                else
                    W.MenuFont(root:CreateButton(item.on == true and item.marked ~= false and Theme:Code("text.menuActive") .. item.text .. "|r" or item.text, item.func))
                end
            end
        end)
    elseif EasyMenu then
        W.menuFrame = W.menuFrame or CreateFrame("Frame", frameName, UIParent, "UIDropDownMenuTemplate")
        local menu = {}
        for i, item in ipairs(items) do menu[i] = { text = item.text, func = item.func, isTitle = item.title, notCheckable = true } end
        EasyMenu(menu, W.menuFrame, owner, 0, 0, "MENU")
    else
        -- No menu API: go to the next one.
        local choices, current = {}, 0
        for _, item in ipairs(items) do
            if not item.title then choices[#choices + 1] = item end
            if item.on then current = #choices end
        end
        choices[current % #choices + 1].func()
    end
end

---------------------------------------------------------------------------
-- A list of reused rows that scrolls with the mouse wheel when it doesn't fit.
-- opts: rows (how many to make), make(row), fill(row, item), height(item, index).
-- The first `items.pinned` (1 unless set) stay on top while the rest scrolls.
---------------------------------------------------------------------------
function W.List(parent, x, y, width, height, opts)
    local list = { rows = {}, items = {}, offset = 0 }
    local f = CreateFrame("Frame", nil, parent)
    W.Place(f, x, y, width, height)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        list.offset = list.offset - delta
        list:Draw()
        W.RefreshTooltip()
    end)
    list.frame = f
    for i = 1, opts.rows do
        local row = CreateFrame("Button", nil, f)
        opts.make(row)
        W.PassDrag(row)
        row:Hide()
        list.rows[i] = row
    end
    -- A thin bar in the gap on the right shows where the list is, and can be dragged.
    local track = W.Solid(f, "BACKGROUND", "controls.scrollTrack")
    track:SetPoint("TOPLEFT", f, "TOPRIGHT", 5, 0)
    track:SetSize(5, height)
    local max, travel, grabbed = 0, 1, 0 -- how far it scrolls, and the room its thumb has for that
    local thumb = W.Thumb(f, function() grabbed = list.offset end, function(_, dy)
        local offset = math.max(0, math.min(max, math.floor(grabbed - dy * max / travel + 0.5)))
        if offset ~= list.offset then
            list.offset = offset
            list:Draw()
        end
    end)
    list.track, list.thumb = track, thumb

    function list:Set(items)
        self.items = items
        self:Draw()
    end

    -- Moves the list, or makes it shorter; `y` and `h` as for W.List.
    function list:SetArea(top, h)
        if h == height and top == y then return end
        y, height = top, h
        W.Place(f, x, y, width, height)
        track:SetSize(5, height)
    end

    function list:Draw()
        local items, pinned = self.items, self.items.pinned or 1
        local over = -height
        max = 0
        for i, item in ipairs(items) do over = over + opts.height(item, i) end
        while over > 0 and items[pinned + max + 1] do
            over = over - opts.height(items[pinned + max + 1], pinned + max + 1)
            max = max + 1
        end
        self.offset = math.max(0, math.min(max, self.offset))
        local top, used = 0, 0
        for i, item in ipairs(items) do
            if i <= pinned or i > pinned + self.offset then
                local h = opts.height(item, i)
                if top + h > height or used == #self.rows then break end
                used = used + 1
                local row = self.rows[used]
                row.item = item
                W.Place(row, 0, top, width, h)
                opts.fill(row, item, h)
                row:Show()
                top = top + h
            end
        end
        for i = used + 1, #self.rows do self.rows[i]:Hide() end
        track:SetShown(max > 0)
        thumb:SetShown(max > 0)
        if max > 0 then
            local size = math.max(18, height * (#items - pinned - max) / (#items - pinned))
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPLEFT", f, "TOPRIGHT", 5, -(height - size) * self.offset / max)
            thumb:SetSize(5, size)
            travel = math.max(1, height - size)
        end
    end

    -- Scrolls just enough to show item `index`, counting only rows of one height.
    function list:Reveal(index, visible)
        local at = index - (self.items.pinned or 1)
        if at <= self.offset then self.offset = math.max(0, at - 1) end
        if at > self.offset + visible then self.offset = at - visible end
        self:Draw()
    end
    return list
end
