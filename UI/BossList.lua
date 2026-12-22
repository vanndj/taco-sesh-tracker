-- Taco Sesh Tracker: the boss rows in the live window, under the run badge. Each state has its
-- own shape: a red dot while alive, a green check once killed, a silver star for a rare. In each
-- wing the killed bosses and the living rares fold into one line each, which a click opens.
local _, ns = ...
local BL = {}
ns.BossList = BL
local W, Format, Theme = ns.Widgets, ns.Format, ns.Theme

local ROW, MARK, NAME_X, GAP = 14, 10, 14, 4
local TOP, BOTTOM, RARE_GAP, WING_GAP = 2, 5, 4, 2
local ALIVE, DEAD, RARE, DEAD_RARE = "semantic.bossAlive", "semantic.bossDead", "semantic.bossRare", "semantic.bossDeadRare"

BL.rows, BL.headings, BL.folds = {}, {}, {} -- made when first needed, then reused

local function settings()
    return ns.db.settings.live
end

-- The setting that keeps each fold line open, for all wings at once.
local OPEN = { killed = "bossKilledOpen", rares = "bossRaresOpen" }

local function mark(frame)
    local t = frame:CreateTexture(nil, "ARTWORK")
    t:SetSize(MARK, MARK)
    t:SetPoint("LEFT", 0, 0)
    return t
end

local function makeRow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(ROW)
    local row = { frame = f, alive = mark(f), dead = mark(f), star = mark(f) }

    row.alive:SetSize(7, 7)
    row.alive:SetPoint("LEFT", 1, 0)
    Theme:Texture(row.alive, "semantic.bossDot")
    if f.CreateMaskTexture and row.alive.AddMaskTexture then
        local circle = f:CreateMaskTexture()
        circle:SetAllPoints(row.alive)
        circle:SetTexture(Theme:String("chrome.bossDotMask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        row.alive:AddMaskTexture(circle)
    end
    Theme:Icon(row.dead, "chrome.bossKilled")
    Theme:Atlas(row.star, "chrome.bossRareAtlas")

    row.name = W.Text(f, "small", ALIVE)
    row.name:SetPoint("LEFT", NAME_X, 0)
    row.time = W.Text(f, "small", "text.bossTime", "RIGHT")
    row.time:SetPoint("RIGHT", 0, 0)
    local tag = CreateFrame("Frame", nil, f)
    W.Box(tag, "card.tagFill", "card.tagEdge")
    tag.text = W.Text(tag, "small", "text.tag", "CENTER")
    W.SetSize(tag.text, 8)
    tag.text:SetPoint("CENTER", 0, 0)
    row.tag = tag
    return row
end

local function makeFold(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(ROW)
    local fold = { frame = f, dead = mark(f), star = mark(f) }
    Theme:Icon(fold.dead, "chrome.bossKilled")
    Theme:Atlas(fold.star, "chrome.bossRareAtlas")
    fold.label = W.Text(f, "small", DEAD)
    fold.label:SetPoint("LEFT", NAME_X, 0)
    fold.closed = W.Triangle(f, "right", 4, "controls.foldArrow")
    fold.closed:SetPoint("RIGHT", -2, 0)
    fold.open = W.Triangle(f, "down", 4, "controls.foldArrow")
    fold.open:SetPoint("RIGHT", 0, 0)

    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnClick", function(self, button)
        if ns.LiveWindow.WasDragged(self) then return end -- the window was moved by this line
        if button == "RightButton" then
            ns.LiveWindow:OpenMenu(ns.LiveWindow.frame)
        elseif fold.kind then
            local key = OPEN[fold.kind]
            settings()[key] = not (settings()[key] == true)
            ns.LiveWindow:Refresh()
        end
    end)
    -- A fold line takes the mouse, so it hands hovering and dragging on to the window.
    ns.LiveWindow:PassMouse(f, true)
    return fold
end

local function drawFold(fold, kind, count, isOpen, width)
    fold.kind = kind
    local killed = kind == "killed"
    fold.dead:SetShown(killed)
    fold.star:SetShown(not killed)
    local text = killed and count .. " killed" or count .. (count == 1 and " rare" or " rares")
    W.Fit(fold.label, text, math.max(20, width - NAME_X - 8 - GAP))
    Theme:TextColor(fold.label, killed and DEAD or RARE)
    fold.open:SetShown(isOpen)
    fold.closed:SetShown(not isOpen)
end

local function drawRow(row, boss, width)
    row.alive:SetShown(not boss.killed and not boss.rare)
    row.dead:SetShown(boss.killed)
    row.star:SetShown(boss.rare and not boss.killed)

    -- The time and the tag take what they need, and the name gets the rest.
    local room = width - NAME_X
    row.time:SetShown(boss.at ~= nil)
    if boss.at then room = room - W.Fit(row.time, Format.Duration(boss.at), 60) - GAP end
    row.tag:SetShown(boss.rare)
    if boss.rare then
        local tagWidth = W.Fit(row.tag.text, "Rare", 40) + 4
        row.tag:SetSize(tagWidth, 11)
        row.tag:ClearAllPoints()
        row.tag:SetPoint("RIGHT", room + NAME_X - width, 0)
        room = room - tagWidth - GAP
    end
    W.Fit(row.name, boss.name, math.max(20, room))
    local color = boss.rare and (boss.killed and DEAD_RARE or RARE) or (boss.killed and DEAD or ALIVE)
    Theme:TextColor(row.name, color)
end

-- Draws `list` (Bosses:List) into `parent` from `y` down, or hides everything when it is nil.
-- Each wing: its heading, the living bosses, a line for the killed ones (rares too) and one for
-- the living rares; an open line has its rows under it. Returns the y below it.
function BL:Draw(parent, list, y, pad, width)
    local used, wings, folds = 0, 0, 0
    local killedOpen = list and settings().bossKilledOpen == true
    local raresOpen = list and settings().bossRaresOpen == true

    local function row(boss)
        used = used + 1
        local r = self.rows[used]
        if not r then
            r = makeRow(parent)
            self.rows[used] = r
        end
        W.Place(r.frame, pad, -y, width, ROW)
        drawRow(r, boss, width)
        r.frame:Show()
        y = y - ROW
    end

    local function fold(kind, rows, isOpen)
        folds = folds + 1
        local f = self.folds[folds]
        if not f then
            f = makeFold(parent)
            self.folds[folds] = f
        end
        W.Place(f.frame, pad, -y, width, ROW)
        drawFold(f, kind, #rows, isOpen, width)
        f.frame:Show()
        y = y - ROW
        if isOpen then for _, boss in ipairs(rows) do row(boss) end end
    end

    if list then
        y = y - TOP
        for _, group in ipairs(list.groups) do
            if group.heading then
                wings = wings + 1
                if wings > 1 then y = y - WING_GAP end
                local fs = self.headings[wings]
                if not fs then
                    fs = W.Text(parent, "small", "text.wingHeading")
                    self.headings[wings] = fs
                end
                W.Place(fs, pad, -y)
                W.Fit(fs, group.heading, width)
                fs:Show()
                y = y - ROW
            end
            local killed, rares, any = {}, {}, false
            for _, boss in ipairs(group.rows) do
                if boss.killed then
                    killed[#killed + 1] = boss
                elseif boss.rare then
                    rares[#rares + 1] = boss
                else
                    row(boss)
                    any = true
                end
            end
            if #killed > 0 then
                fold("killed", killed, killedOpen)
                any = true
            end
            if #rares > 0 then
                if any then y = y - RARE_GAP end
                fold("rares", rares, raresOpen)
            end
        end
        y = y - BOTTOM
    end
    for i = used + 1, #self.rows do self.rows[i].frame:Hide() end
    for i = wings + 1, #self.headings do self.headings[i]:Hide() end
    for i = folds + 1, #self.folds do self.folds[i].frame:Hide() end
    return y
end
