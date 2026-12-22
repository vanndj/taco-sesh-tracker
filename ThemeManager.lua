-- Taco Sesh Tracker: the theme in use. Each character picks one (saved by player GUID in
-- ns.db.charSettings). A style is read by its path in the theme, such as "text.title"; anything
-- the theme leaves out, or that it gets wrong, comes from "default".
--
-- The style helpers below remember what they styled, so ApplyTheme can restyle it all. Then it
-- fires THEME_CHANGED, and the windows redraw: what they color while drawing reads the theme then.
local _, ns = ...
local TM = ns:NewModule("Theme")

TM.DEFAULT = "default"
TM.revision = 0 -- raised by every ApplyTheme

local function themes()
    return type(TacoSeshThemes) == "table" and TacoSeshThemes or {}
end

-- The value at a dotted path, such as "bars.parts.xp.1".
local function walk(t, path)
    for part in tostring(path):gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        local v = t[part]
        if v == nil and tonumber(part) then v = t[tonumber(part)] end
        t = v
    end
    return t
end

---------------------------------------------------------------------------
-- Which theme
---------------------------------------------------------------------------
function TM:Exists(key)
    return type(key) == "string" and type(themes()[key]) == "table"
end

local function playerGUID()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) == "string" and guid ~= "" and not ns.Secret(guid) then return guid end
    return nil
end

-- This character's settings, made when `create` is set. Nil while the GUID can't be read.
local function charSettings(create)
    local all, guid = ns.db and ns.db.charSettings, playerGUID()
    if type(all) ~= "table" or not guid then return nil end
    local rec = all[guid]
    if type(rec) ~= "table" then
        if not create then return nil end
        rec = {}
        all[guid] = rec
    end
    return rec
end

function TM:SavedKey()
    local rec = charSettings(false)
    return rec and rec.theme or nil
end

-- The theme in use: the chosen one, or "default" when none is chosen or it no longer exists.
function TM:ActiveKey()
    local key = self.key
    if key == nil then key = self:SavedKey() end
    return self:Exists(key) and key or TM.DEFAULT
end

-- Every theme as { key, name, order, group }: "default" first, then those with a numeric order,
-- ascending, then the rest by name.
function TM:List()
    local list = {}
    for key, theme in pairs(themes()) do
        if type(theme) == "table" then
            list[#list + 1] = { key = key, name = type(theme.name) == "string" and theme.name or key,
                order = type(theme.order) == "number" and theme.order or nil,
                group = type(theme.group) == "string" and theme.group or nil }
        end
    end
    table.sort(list, function(a, b)
        if (a.key == TM.DEFAULT) ~= (b.key == TM.DEFAULT) then return a.key == TM.DEFAULT end
        if a.order ~= b.order then
            if a.order and b.order then return a.order < b.order end
            return a.order ~= nil
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return list
end

---------------------------------------------------------------------------
-- Reading styles
---------------------------------------------------------------------------
function TM:Get(path)
    local v = walk(themes()[self:ActiveKey()], path)
    if v == nil then v = walk(themes()[TM.DEFAULT], path) end
    return v
end

-- A text style (texture path, atlas, icon name): the default's when the theme's isn't a string.
function TM:String(path)
    local v = self:Get(path)
    if type(v) ~= "string" then v = walk(themes()[TM.DEFAULT], path) end
    return type(v) == "string" and v or nil
end

local function deepCopy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = type(v) == "table" and deepCopy(v) or v end
    return out
end

local function merge(base, over)
    for k, v in pairs(over) do
        if type(v) == "table" and type(base[k]) == "table" then merge(base[k], v) else base[k] = v end
    end
    return base
end

-- A table style, such as a backdrop: the default one with the theme's keys laid over it.
function TM:Table(path)
    local base, over = walk(themes()[TM.DEFAULT], path), walk(themes()[self:ActiveKey()], path)
    local out = type(base) == "table" and deepCopy(base) or {}
    if type(over) == "table" and over ~= base then merge(out, over) end
    return out
end

local function hexOf(v)
    if type(v) == "table" then v = v[1] end
    return type(v) == "string" and v:match("^%x%x%x%x%x%x$") and v or nil
end

-- r, g, b, a of a color value, or nil when it isn't one.
local function rgba(v)
    local hex = hexOf(v)
    if hex then
        local a = type(v) == "table" and tonumber(v[2]) or 1
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a
    end
    if type(v) == "table" and tonumber(v[1]) and tonumber(v[2]) and tonumber(v[3]) then
        return tonumber(v[1]), tonumber(v[2]), tonumber(v[3]), tonumber(v[4]) or 1
    end
    return nil
end
TM.RGBA = rgba

-- r, g, b, a. A missing or broken color falls back to the default theme's, then to white.
function TM:Color(path)
    local r, g, b, a = rgba(self:Get(path))
    if r == nil then r, g, b, a = rgba(walk(themes()[TM.DEFAULT], path)) end
    if r == nil then return 1, 1, 1, 1 end
    return r, g, b, a
end

-- { r, g, b }, as the status bars and chart parts take it.
function TM:RGB(path)
    local r, g, b = self:Color(path)
    return { r, g, b }
end

-- "rrggbb" for a color code.
function TM:Hex(path)
    local hex = hexOf(self:Get(path)) or hexOf(walk(themes()[TM.DEFAULT], path))
    if hex then return hex end
    local r, g, b = self:Color(path)
    local function byte(x) return math.max(0, math.min(255, math.floor(x * 255 + 0.5))) end
    return string.format("%02x%02x%02x", byte(r), byte(g), byte(b))
end

-- "|cffrrggbb", to color text inline; end it with "|r".
function TM:Code(path)
    return "|cff" .. self:Hex(path)
end

function TM:Number(path, fallback)
    local v = tonumber(self:Get(path))
    if v == nil then v = tonumber(walk(themes()[TM.DEFAULT], path)) end
    return v or fallback
end

-- A font object name from text.fonts.
function TM:FontName(key)
    local name = self:Get("text.fonts." .. key)
    if type(name) ~= "string" then name = walk(themes()[TM.DEFAULT], "text.fonts." .. key) end
    return type(name) == "string" and name or "GameFontHighlight"
end

---------------------------------------------------------------------------
-- Styling regions. Each helper styles now and again on ApplyTheme.
---------------------------------------------------------------------------
local styled = setmetatable({}, { __mode = "k" }) -- region -> { [kind] = { fn, n, ... } }

local function sameArgs(e, fn, ...)
    if not e or e.fn ~= fn or e.n ~= select("#", ...) then return false end
    for i = 1, e.n do
        if e[i] ~= (select(i, ...)) then return false end
    end
    return true
end

local function remember(region, kind, fn, ...)
    local entry = styled[region]
    if not entry then
        entry = {}
        styled[region] = entry
    end
    -- Windows restyle rows on every redraw: keep the entry when nothing changed.
    if not sameArgs(entry[kind], fn, ...) then entry[kind] = { fn = fn, n = select("#", ...), ... } end
    fn(region, ...)
    return region
end

local function setTexture(t, path) t:SetColorTexture(TM:Color(path)) end
local function setTextColor(fs, path)
    local r, g, b, a = TM:Color(path)
    fs:SetTextColor(r, g, b, a)
end
-- r, g, b, a of a color value, white when it isn't one.
local function colorOrWhite(v)
    local r, g, b, a = rgba(v)
    if r == nil then return 1, 1, 1, 1 end
    return r, g, b, a
end

-- The backdrop of `path` and its colors. A good art at `artPath` replaces it with its own, or with
-- none.
local function setBackdrop(f, path, bg, border, artPath)
    if not f.SetBackdrop then return end
    local art = artPath and TM:ArtSpec(artPath)
    if art then
        if art.backdrop then
            f:SetBackdrop(art.backdrop)
            f:SetBackdropColor(colorOrWhite(art.backdropColor))
            f:SetBackdropBorderColor(colorOrWhite(art.backdropBorder))
        else
            f:SetBackdrop(nil)
        end
        return
    end
    if not path then return f:SetBackdrop(nil) end
    f:SetBackdrop(TM:Table(path))
    f:SetBackdropColor(TM:Color(bg))
    f:SetBackdropBorderColor(TM:Color(border))
end
local function setFile(t, path, prefix) t:SetTexture((prefix or "") .. (TM:String(path) or "")) end
local function setTexCoord(t, path)
    local c = TM:Table(path)
    t:SetTexCoord(c[1] or 0, c[2] or 1, c[3] or 0, c[4] or 1)
end
local function setBarTexture(bar, path) bar:SetStatusBarTexture(TM:String(path) or "") end

-- The font file the theme draws text.fonts[key] in, or nil for the font object's own.
function TM:FontFile(key)
    local file = self:String(key == "hero" and "text.heroFile" or "text.fontFile")
    return file ~= "" and file or nil
end

-- Puts a font string back on a font object. A string that had SetFont keeps that face through
-- SetFontObject, so the object's own file is set too, and the alignment is kept.
local function useObject(fs, object)
    local justify = fs.GetJustifyH and fs:GetJustifyH()
    fs:SetFontObject(object)
    if object.GetFont then
        local file, size, flags = object:GetFont()
        if file then fs:SetFont(file, size, flags) end
    end
    if type(justify) == "string" then fs:SetJustifyH(justify) end
end

-- A font string is made with its font object; restyling changes the object when the theme names
-- another one, or to drop a font file. Then the file and the size it was given are set again.
local function setFont(fs, key, size, flagsPath)
    local name, override = TM:FontName(key), TM:FontFile(key)
    local changed = fs._themeFont ~= nil and fs._themeFont ~= name
    if (changed or (fs._themeFile and not override)) and _G[name] and fs.SetFontObject then
        useObject(fs, _G[name])
        fs._themeFile = nil
    end
    fs._themeFont = name
    if size or override then
        local file, current, flags = fs:GetFont()
        if flagsPath then flags = TM:String(flagsPath) end
        if file then
            fs:SetFont(override or file, size or current, flags)
            fs._themeFile = override
        end
    end
end

local function setButtonTextures(b, normal, pushed, highlight)
    if normal then b:SetNormalTexture(TM:String(normal) or "") end
    if pushed then b:SetPushedTexture(TM:String(pushed) or "") end
    if highlight then b:SetHighlightTexture(TM:String(highlight) or "") end
end
local function setAtlas(t, path) t:SetAtlas(TM:String(path) or "") end

-- Art that only some themes draw: shown while the theme has the style, hidden when it has none.
-- A band { height, inset, from, to }: a vertical fade along the top of its parent, from `from` at
-- the top edge to `to` at the bottom.
local function setGradient(t, path)
    local band = TM:Get(path)
    local r1, g1, b1, a1 = rgba(type(band) == "table" and band.from)
    local r2, g2, b2, a2 = rgba(type(band) == "table" and band.to)
    if not r1 or not r2 then return t:Hide() end
    local inset = tonumber(band.inset) or 0
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", inset, -inset)
    t:SetPoint("TOPRIGHT", -inset, -inset)
    t:SetHeight(tonumber(band.height) or 20)
    t:SetColorTexture(1, 1, 1, 1)
    -- Newer clients take two colors, older ones eight numbers; the bottom color comes first.
    local done = t.SetGradient and CreateColor
        and pcall(t.SetGradient, t, "VERTICAL", CreateColor(r2, g2, b2, a2), CreateColor(r1, g1, b1, a1))
    if not done and t.SetGradientAlpha then
        done = pcall(t.SetGradientAlpha, t, "VERTICAL", r2, g2, b2, a2, r1, g1, b1, a1)
    end
    if not done then t:SetColorTexture(r1, g1, b1, a1 / 2) end -- no fade: a faint flat band
    t:Show()
end

---------------------------------------------------------------------------
-- Art: a theme value { parts = { ... }, ... } drawn in textures over a frame. A part has one
-- source (color, file or atlas), and fits its anchor whole, in 3 or 9 slices, or as an edge strip.
-- A wrong field falls back to its default; a part without a usable source makes the whole art
-- unusable, and the window draws its plain look.
---------------------------------------------------------------------------
TM.POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local LAYERS = { BACKGROUND = true, BORDER = true, ARTWORK = true, OVERLAY = true, HIGHLIGHT = true }
-- Where each point sits in a box, as shares of its width from the left and its height from the top.
local SHARE = { TOPLEFT = { 0, 0 }, TOP = { 0.5, 0 }, TOPRIGHT = { 1, 0 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 1 }, BOTTOM = { 0.5, 1 }, BOTTOMRIGHT = { 1, 1 } }

local function num(v, default)
    if type(v) == "number" then return v end
    return default
end

-- Four numbers of a table, each its default when it isn't one.
local function four(v, a, b, c, d)
    if type(v) ~= "table" then return a, b, c, d end
    return num(v[1], a), num(v[2], b), num(v[3], c), num(v[4], d)
end

local function sizeOf(v)
    if type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" and v[1] > 0 and v[2] > 0 then
        return v[1], v[2]
    end
end

-- The client's info for an atlas and the file it lives in, or nil for one it doesn't know.
function TM:AtlasInfo(name)
    if type(name) ~= "string" or name == "" then return nil end
    local get = type(C_Texture) == "table" and C_Texture.GetAtlasInfo
    if type(get) ~= "function" then return nil end
    local done, info = pcall(get, name)
    if not done or type(info) ~= "table" then return nil end
    local file = info.file or info.filename
    if type(file) ~= "string" and type(file) ~= "number" then return nil end
    if type(info.leftTexCoord) ~= "number" or type(info.rightTexCoord) ~= "number"
        or type(info.topTexCoord) ~= "number" or type(info.bottomTexCoord) ~= "number" then
        return nil
    end
    return info, file
end

-- "color", "file" or "atlas" for a part with a source it can draw.
local function sourceKind(part)
    if part.color ~= nil then return rgba(part.color) and "color" or nil end
    if part.file ~= nil then
        return type(part.file) == "string" and part.file ~= "" and sizeOf(part.size) and "file" or nil
    end
    if part.atlas ~= nil then return sizeOf(part.size) and TM:AtlasInfo(part.atlas) and "atlas" or nil end
    return nil
end

-- Whether the client can take a backdrop: file names, sizes above zero, insets in numbers.
local function goodBackdrop(bd)
    if type(bd) ~= "table" then return false end
    for _, k in ipairs({ "bgFile", "edgeFile" }) do
        if bd[k] ~= nil and type(bd[k]) ~= "string" then return false end
    end
    for _, k in ipairs({ "tileSize", "edgeSize" }) do
        if bd[k] ~= nil and not (type(bd[k]) == "number" and bd[k] > 0) then return false end
    end
    if bd.insets == nil then return true end
    if type(bd.insets) ~= "table" then return false end
    for _, k in ipairs({ "left", "right", "top", "bottom" }) do
        if type(bd.insets[k]) ~= "number" then return false end
    end
    return true
end

local function checkArt(art)
    if type(art) ~= "table" or type(art.parts) ~= "table" or #art.parts == 0 then return nil end
    if art.backdrop ~= nil and not goodBackdrop(art.backdrop) then return nil end
    local count = 0
    for _ in pairs(art.parts) do count = count + 1 end
    if count ~= #art.parts then return nil end
    for i = 1, #art.parts do
        local part = art.parts[i]
        if type(part) ~= "table" or not sourceKind(part) then return nil end
    end
    return art
end

-- The art at `path`, or nil unless every part of it can be drawn. The windows ask every second,
-- so the answer is kept until the theme is applied again.
local checked = {}
function TM:ArtSpec(path)
    local art = self:Get(path)
    local c = checked[path]
    if not c then
        c = {}
        checked[path] = c
    end
    if c.revision ~= self.revision or c.art ~= art then
        c.revision, c.art, c.spec = self.revision, art, checkArt(art)
    end
    return c.spec
end

-- { point, relPoint, x, y } of a part's p1 or p2, or nil.
local function pointOf(p)
    if type(p) ~= "table" or not TM.POINTS[p[1]] then return nil end
    return { p[1], TM.POINTS[p[2]] and p[2] or p[1], num(p[3], 0), num(p[4], 0) }
end

-- The source pixels a stretch of the cropped image shows; a flipped image counts from its far end.
local function pixels(start, length, from, to, flipped)
    if flipped then return start + length - to, start + length - from end
    return start + from, start + to
end

-- The next texture of a slot's pool, with its layer set and no points.
local function grab(frame, list, i, layer, sub)
    local t = list[i]
    if not t then
        t = frame:CreateTexture(nil, layer, nil, sub)
        list[i] = t
    end
    t:SetDrawLayer(layer, sub)
    t:ClearAllPoints()
    t:Show()
    return t
end

-- Draws one part into the pool after texture n; returns how many textures are used now.
local function drawPart(frame, list, n, part, anchor)
    local kind = sourceKind(part)
    local info, file, r, g, b, a
    if kind == "color" then
        r, g, b, a = rgba(part.color)
    elseif kind == "file" then
        file = part.file
    else
        info, file = TM:AtlasInfo(part.atlas)
    end
    local layer = LAYERS[part.layer] and part.layer or "BACKGROUND"
    local sub = math.max(-8, math.min(7, num(part.sub, 2)))
    local tr, tg, tb, ta = rgba(part.tint)
    if tr == nil then tr, tg, tb, ta = 1, 1, 1, 1 end
    local blend = part.add == true and "ADD" or "BLEND"
    local flipH, flipV, turn = part.flipH == true, part.flipV == true, part.turn == true

    -- The pixel size of the source, its crop, and where it lies in the texture's own range.
    local sw, sh = 1, 1
    local cl, cr, ct, cb = 0, 1, 0, 1
    local L, R, T, B = 0, 1, 0, 1
    if kind ~= "color" then
        sw, sh = sizeOf(part.size)
        cl, cr, ct, cb = four(part.crop, 0, sw, 0, sh)
        if info then L, R, T, B = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord end
    end
    local cw, ch = cr - cl, cb - ct

    -- Texture coordinates of a stretch [x0, x1] x [y0, y1] of the cropped image, as seen on screen.
    local function coords(x0, x1, y0, y1, whole)
        local sx0, sx1 = pixels(cl, cw, x0, x1, flipH)
        local sy0, sy1 = pixels(ct, ch, y0, y1, flipV)
        local u0, u1 = L + (R - L) * sx0 / sw, L + (R - L) * sx1 / sw
        local v0, v1 = T + (B - T) * sy0 / sh, T + (B - T) * sy1 / sh
        if flipH then u0, u1 = u1, u0 end
        if flipV then v0, v1 = v1, v0 end
        if turn and whole then return { u0, v1, u1, v1, u0, v0, u1, v0 } end
        return { u0, u1, v0, v1 }
    end

    local count = n
    -- One texture, between two points or by one point and a size.
    local function put(texCoord, p1, p2, w, h)
        count = count + 1
        local t = grab(frame, list, count, layer, sub)
        if kind == "color" then
            t:SetColorTexture(r, g, b, a)
            t:SetVertexColor(1, 1, 1, 1)
            t:SetTexCoord(0, 1, 0, 1)
        else
            t:SetTexture(file)
            t:SetTexCoord(unpack(texCoord))
            t:SetVertexColor(tr, tg, tb, ta)
        end
        t:SetBlendMode(blend)
        t:SetPoint(p1[1], anchor, p1[2], p1[3], p1[4])
        if p2 then t:SetPoint(p2[1], anchor, p2[2], p2[3], p2[4]) end
        if w and h then t:SetSize(w, h) elseif w then t:SetWidth(w) elseif h then t:SetHeight(h) end
    end
    local function whole() return kind ~= "color" and coords(0, cw, 0, ch, true) or nil end

    local p1, p2 = pointOf(part.p1), pointOf(part.p2)
    local w, h = num(part.w, nil), num(part.h, nil)
    if p1 and not p2 and not (w and h) then p1 = nil end -- one point and no size place nothing
    local ol, orr, ot, ob = four(part.out, 0, 0, 0, 0)
    local scale = num(part.scale, 1)
    if scale <= 0 then scale = 1 end

    -- The 3-slice's caps in source pixels.
    local capL, capR
    if type(part.cut) == "number" and part.cut > 0 then
        capL, capR = part.cut, part.cut
    elseif type(part.cut) == "table" and type(part.cut[1]) == "number" and type(part.cut[2]) == "number"
        and part.cut[1] >= 0 and part.cut[2] >= 0 then
        capL, capR = part.cut[1], part.cut[2]
    end
    local margin = type(part.margin) == "number" and part.margin > 0 and part.margin or nil
    local edge = type(part.edge) == "number" and part.edge > 0 and part.edge or nil

    if p1 and p2 then
        put(whole(), p1, p2, w, h)
    elseif p1 then
        if capL and kind ~= "color" then
            local share = SHARE[p1[1]][1]
            local left, right = capL * scale, capR * scale
            local mid = math.max(0, w - left - right)
            local x0, x1 = capL, cw - capR
            local function slice(offset, width, texCoord)
                put(texCoord, { p1[1], p1[2], p1[3] + offset + share * (width - w), p1[4] }, nil, width, h)
            end
            slice(0, left, coords(0, x0, 0, ch))
            slice(left, mid, coords(x0, x1, 0, ch))
            slice(w - right, right, coords(x1, cw, 0, ch))
        else
            put(whole(), p1, nil, w, h)
        end
    elseif edge and kind == "file" then
        -- A backdrop edge file: left, right, top, bottom, then the four corners, side by side.
        local e = edge
        local function piece(i, a1, a2, width, height)
            local u0, u1 = i / 8, (i + 1) / 8
            local texCoord = { u0, u1, 0, 1 }
            if i == 2 or i == 3 then texCoord = { u0, 1, u1, 1, u0, 0, u1, 0 } end
            put(texCoord, a1, a2, width, height)
        end
        piece(0, { "TOPLEFT", "TOPLEFT", -ol, ot - e }, { "BOTTOMLEFT", "BOTTOMLEFT", -ol, -ob + e }, e, nil)
        piece(1, { "TOPRIGHT", "TOPRIGHT", orr, ot - e }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob + e }, e, nil)
        piece(2, { "TOPLEFT", "TOPLEFT", -ol + e, ot }, { "TOPRIGHT", "TOPRIGHT", orr - e, ot }, nil, e)
        piece(3, { "BOTTOMLEFT", "BOTTOMLEFT", -ol + e, -ob }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr - e, -ob }, nil, e)
        piece(4, { "TOPLEFT", "TOPLEFT", -ol, ot }, nil, e, e)
        piece(5, { "TOPRIGHT", "TOPRIGHT", orr, ot }, nil, e, e)
        piece(6, { "BOTTOMLEFT", "BOTTOMLEFT", -ol, -ob }, nil, e, e)
        piece(7, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob }, nil, e, e)
    elseif margin and kind ~= "color" then
        local e = margin * scale
        local xs, ys = { 0, margin, cw - margin, cw }, { 0, margin, ch - margin, ch }
        local function cell(row, col, a1, a2, width, height)
            put(coords(xs[col], xs[col + 1], ys[row], ys[row + 1]), a1, a2, width, height)
        end
        cell(1, 1, { "TOPLEFT", "TOPLEFT", -ol, ot }, nil, e, e)
        cell(1, 2, { "TOPLEFT", "TOPLEFT", -ol + e, ot }, { "TOPRIGHT", "TOPRIGHT", orr - e, ot }, nil, e)
        cell(1, 3, { "TOPRIGHT", "TOPRIGHT", orr, ot }, nil, e, e)
        cell(2, 1, { "TOPLEFT", "TOPLEFT", -ol, ot - e }, { "BOTTOMLEFT", "BOTTOMLEFT", -ol, -ob + e }, e, nil)
        cell(2, 2, { "TOPLEFT", "TOPLEFT", -ol + e, ot - e }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr - e, -ob + e })
        cell(2, 3, { "TOPRIGHT", "TOPRIGHT", orr, ot - e }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob + e }, e, nil)
        cell(3, 1, { "BOTTOMLEFT", "BOTTOMLEFT", -ol, -ob }, nil, e, e)
        cell(3, 2, { "BOTTOMLEFT", "BOTTOMLEFT", -ol + e, -ob }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr - e, -ob }, nil, e)
        cell(3, 3, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob }, nil, e, e)
    elseif capL and kind ~= "color" then
        local left, right = capL * scale, capR * scale
        local x0, x1 = capL, cw - capR
        put(coords(0, x0, 0, ch), { "TOPLEFT", "TOPLEFT", -ol, ot }, { "BOTTOMLEFT", "BOTTOMLEFT", -ol, -ob }, left, nil)
        put(coords(x0, x1, 0, ch), { "TOPLEFT", "TOPLEFT", -ol + left, ot }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr - right, -ob })
        put(coords(x1, cw, 0, ch), { "TOPRIGHT", "TOPRIGHT", orr, ot }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob }, right, nil)
    else
        put(whole(), { "TOPLEFT", "TOPLEFT", -ol, ot }, { "BOTTOMRIGHT", "BOTTOMRIGHT", orr, -ob })
    end
    return count
end

-- Draws or hides the art `path` in the textures of `slot` on `frame`; see TM:Skin.
local function drawSkin(frame, slot, path, plain, anchor)
    local slots = rawget(frame, "_art")
    if not slots then
        slots = {}
        frame._art = slots
    end
    local list = slots[slot]
    if not list then
        list = {}
        slots[slot] = list
    end
    anchor = anchor or frame
    -- Windows redraw every second: nothing to do while the theme, the art and the anchor are the same.
    if list.revision == TM.revision and list.path == path and list.anchor == anchor then return end
    local art = path and TM:ArtSpec(path) or nil
    local used = 0
    if art then
        for i = 1, #art.parts do used = drawPart(frame, list, used, art.parts[i], anchor) end
    end
    for i = used + 1, #list do list[i]:Hide() end
    -- Regions that never stepped aside keep the alpha they have.
    if art or list.spec then
        for _, region in ipairs(plain or {}) do region:SetAlpha(art and 0 or 1) end
    end
    list.revision, list.path, list.anchor, list.spec = TM.revision, path, anchor, art
end

-- Draws the art at `path` in textures on `frame`, against `anchor` (the frame by default), and
-- hides the regions of `plain` while it does. Without art (path nil, or one the client can't
-- draw) it hides the textures and shows the plain regions. Returns the art, or nil. Pass the same
-- `plain` table each time. The textures are kept per frame and slot, and drawn again only when
-- the theme, the path or the anchor changes.
function TM:Skin(frame, slot, path, plain, anchor)
    remember(frame, "skin:" .. slot, drawSkin, slot, path, plain, anchor)
    return rawget(frame, "_art")[slot].spec
end

-- Puts a text's color back after art colored it: the theme's own for it, if it has one.
function TM:RestoreTextColor(fs)
    local e = styled[fs] and styled[fs].textColor
    if not e then return false end
    e.fn(fs, unpack(e, 1, e.n))
    return true
end

function TM:Texture(t, path) return remember(t, "color", setTexture, path) end
-- A button's normal, pushed and highlight textures; any of them may be nil.
function TM:ButtonTextures(b, normal, pushed, highlight)
    return remember(b, "buttonTextures", setButtonTextures, normal, pushed, highlight)
end
function TM:Atlas(t, path) return remember(t, "atlas", setAtlas, path) end
function TM:TextColor(fs, path) return remember(fs, "textColor", setTextColor, path) end
function TM:Backdrop(f, path, bg, border, artPath)
    return remember(f, "backdrop", setBackdrop, path, bg, border, artPath)
end
function TM:Icon(t, path, prefix) return remember(t, "file", setFile, path, prefix) end
function TM:TexCoord(t, path) return remember(t, "texCoord", setTexCoord, path) end
function TM:BarTexture(bar, path) return remember(bar, "barTexture", setBarTexture, path) end
-- Optional art (frame.topBand): drawn only while the theme has it.
function TM:Gradient(t, path) return remember(t, "gradient", setGradient, path) end

-- A font string in the font text.fonts[key].
function TM:FontString(parent, layer, key)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", self:FontName(key))
    fs._themeFont = self:FontName(key)
    styled[fs] = styled[fs] or {}
    styled[fs].font = { fn = setFont, n = 3, key, nil, nil }
    setFont(fs, key)
    return fs
end

-- Sets a font string's size (and with `flagsPath` its flags), kept when the font changes.
function TM:FontSize(fs, size, flagsPath)
    local entry = styled[fs] and styled[fs].font
    local key = entry and entry[1]
    if not key then
        local file, _, flags = fs:GetFont()
        if flagsPath then flags = self:String(flagsPath) end
        if file then fs:SetFont(file, size, flags) end
        return fs
    end
    return remember(fs, "font", setFont, key, size, flagsPath)
end

---------------------------------------------------------------------------
-- Switching
---------------------------------------------------------------------------
-- Restyles everything the helpers styled, then lets the windows redraw. The font goes first:
-- a new font object brings its own color, which the text color then replaces.
function TM:ApplyTheme()
    self.revision = self.revision + 1 -- art drawn before is drawn again
    for region, entry in pairs(styled) do
        if entry.font then entry.font.fn(region, unpack(entry.font, 1, entry.font.n)) end
        for kind, e in pairs(entry) do
            if kind ~= "font" and e.fn ~= drawSkin then e.fn(region, unpack(e, 1, e.n)) end
        end
    end
    -- Art goes last: it hides plain regions by their alpha, which a gradient would set again.
    for region, entry in pairs(styled) do
        for _, e in pairs(entry) do
            if e.fn == drawSkin then e.fn(region, unpack(e, 1, e.n)) end
        end
    end
    ns:Fire("THEME_CHANGED", self:ActiveKey())
end

-- Picks this character's theme and applies it. Returns false for a theme that doesn't exist.
function TM:SetTheme(key)
    if not self:Exists(key) then return false end
    self.key = key
    local rec = charSettings(true)
    if rec then rec.theme = key end
    self:ApplyTheme()
    return true
end

-- Before any window is made: read the character's theme, and let colors read at load catch up.
function TM:OnLogin()
    self.key = self:SavedKey()
    if self:ActiveKey() ~= TM.DEFAULT then self:ApplyTheme() end
end
