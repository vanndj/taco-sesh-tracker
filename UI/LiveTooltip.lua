-- Taco Sesh Tracker: the live window's hover tooltip. One card for each stat earned this session, or
-- in the run that is on (but not a battleground),
-- with its rate, how that compares with your usual, its goal and where it came from.
--
-- Each card is first described as a table (name, total, rate, ..., lines) and then drawn into
-- texts that are made once and reused, so a refresh creates nothing.
local _, ns = ...
local T = {}
ns.LiveTooltip = T

local Stats, Format, D, W, Theme = ns.Stats, ns.Format, ns.HistoryData, ns.Widgets, ns.Theme

local WIDTH, PAD = 290, 15                 -- the frame, and from its edge to the content
local INNER = WIDTH - 2 * PAD
local TEXT_X, ICON = 42, 26                -- in a card: where the text starts, and the icon
local COLUMN = INNER - TEXT_X - 8          -- the width of a card's text
local ROW, CARD_GAP, BAR, COIN = 15, 4, 7, 11
local RATE_MIN, RATE_MAX = 50, 90          -- the column of rates in the detail lines
local FACTIONS = 6                         -- the card's own and five more
local LINES = 10                           -- the most detail lines a card can have
local SEGMENTS = 3
local KEYS = { "xp", "honor", "rep", "gold", "jumps" }

local END = "|r"

local function grey(text) return D.GREY .. text .. END end
local function round(n) return math.floor(n + 0.5) end

---------------------------------------------------------------------------
-- What each card says
---------------------------------------------------------------------------
local function rateText(n, active, fmt)
    local rate = Stats.PerHour(n, active)
    return rate and (fmt(round(rate)) .. "/hr") or Format.NONE
end

-- The other records that have this stat, read once per opened tooltip.
local function othersFor(self, q)
    local key = D.Stat(q) .. (q.faction or "")
    local others = self.peers[key]
    if not others then
        others = {}
        for _, x in ipairs(D.Peers(self.entries, self.entry, q)) do
            if x ~= self.entry then others[#others + 1] = x end
        end
        self.peers[key] = others
    end
    return others
end

-- The rate line: this session or run per hour, and how that compares with the usual. A run is held
-- against the runs of its name, and says nothing while there are none to hold it against.
-- `stat` is the tab's own when left out.
local function rateLine(self, card, tab, faction, stat)
    local e = self.entry
    local run = e.kind == "run"
    stat = stat or tab
    local q = { tab = tab, gold = tab == "gold" and stat or nil, faction = faction, perHour = true, scope = run and "runs" or "sessions" }
    local value = D.Value(e, q)
    card.rate = value and (D.Full(stat, value, COIN) .. grey("/hr")) or Format.NONE
    if (D.Amount(e.record.stats, stat, faction) or 0) == 0 then return end
    local peers = { e }
    for _, x in ipairs(othersFor(self, q)) do peers[#peers + 1] = x end
    if run then
        local rated = false
        for i = 2, #peers do rated = rated or D.Value(peers[i], q) ~= nil end
        if not rated then return end
    end
    if D.IsShort(e, q) then
        card.compare = grey("Too short to compare")
        return
    end
    card.compare = D.Compare(e, q, peers, true) -- the title names the run
end

-- A line with `stack` set puts its amount and rate under its name when they don't fit beside it.
local function add(card, label, value, rate, color)
    local line = { label = label, value = value, rate = rate, color = color }
    card.lines[#card.lines + 1] = line
    return line
end

local function count(card, label, n, active)
    add(card, label, Format.Number(n), rateText(n, active, Format.Number))
end

-- A bar `value` of `size` long, with a text under each end.
local function goal(card, value, size, color, left, right)
    local share = size > 0 and math.max(0, math.min(1, value / size)) or 0
    card.segments = { { share = share, color = color } }
    card.left, card.right = left, right
end

local function timeTo(what, left, rate)
    return grey(what .. " in ") .. Format.TimeLeft(left, rate)
end

local CARDS = {}

function CARDS.xp(self, st, active)
    local total = Stats.TotalXP(st)
    if total <= 0 then return nil end
    local card = { name = D.TEXT.xp.name, icon = W.Icon("xp"), total = D.Signed("xp", total), lines = {} }
    rateLine(self, card, "xp")
    if not (ns.Attribution and ns.Attribution:IsMaxLevel()) then
        local xp, size = UnitXP("player") or 0, UnitXPMax("player") or 0
        goal(card, xp, size, Theme:RGB("bars.tipXp"), grey(Format.Progress(xp, size, false)),
            timeTo("Level " .. ((UnitLevel("player") or 0) + 1), size - xp, Stats.PerHour(total, active)))
    end
    for _, part in ipairs(D.Parts(st, "xp")) do
        if part.amount > 0 then add(card, part.text, D.Full("xp", part.amount)) end
    end
    if st.kills > 0 then count(card, "Mobs killed", st.kills, active) end
    return card
end

function CARDS.honor(self, st, active)
    if not Stats.HasHonor(st) and st.rankPoints <= 0 then return nil end
    local card = { name = D.TEXT.honor.name, icon = Format.PvPIcon(), total = D.Signed("honor", st.honor), lines = {} }
    rateLine(self, card, "honor")
    local held, cap = ns.Honor:Cap()
    if held then
        local right = held >= cap and (Theme:Code("semantic.cap") .. "Cap reached" .. END)
            or timeTo("Cap", cap - held, Stats.PerHour(st.honor, active))
        goal(card, held, cap, Theme:RGB("bars.tipHonor"), grey(Format.Progress(held, cap, false)), right)
    end
    count(card, "Honorable kills", st.honorKills, active)
    count(card, "Killing blows", st.killingBlows, active)
    if st.rankPoints > 0 then count(card, "Rank Points", st.rankPoints, active) end
    local matches = Stats.Matches(self.entry.record.runs)
    if matches.played > 0 then add(card, "Battlegrounds", Format.Matches(matches, ", ")) end
    if matches.winRuns > 0 then add(card, "Honor per win", Format.Number(matches.winHonor / matches.winRuns)) end
    if matches.lossRuns > 0 then add(card, "Honor per loss", Format.Number(matches.lossHonor / matches.lossRuns)) end
    return card
end

function CARDS.rep(self, st, active)
    local list = Stats.RepList(st)
    local top = list[1]
    if not top then return nil end
    local card = { name = top.name, icon = W.Icon("rep"), total = D.Signed("rep", top.net), lines = {} }
    rateLine(self, card, "rep", top.id)
    local reaction, label, into, size, nextLabel = ns.Reputation:Progress(top.id)
    if reaction then
        local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
        local color = c and { c.r, c.g, c.b } or Theme:RGB("bars.standing")
        if nextLabel then
            goal(card, into, size, color, grey(label .. " " .. Format.Progress(into, size, false)),
                timeTo(nextLabel, size - into, Stats.PerHour(top.net, active)))
        else
            goal(card, 1, 1, color, grey(label), nil)
        end
    end
    for i = 2, math.min(#list, FACTIONS) do
        local f = list[i]
        add(card, f.name, D.Signed("rep", f.net), rateText(f.net, active, Format.Number))
    end
    if #list > FACTIONS then add(card, grey("and " .. (#list - FACTIONS) .. " more")) end
    return card
end

local function shortMoney(v) return D.Short("gold", v) end

-- Splits a card's bar over the parts that have something, with a line for each.
local function addParts(card, parts, total, name)
    local sources = {}
    for _, part in ipairs(parts) do
        if part.amount > 0 then sources[#sources + 1] = part end
    end
    local stacked = #sources > 1
    if stacked then card.segments = {} end
    for i, part in ipairs(sources) do
        if stacked then card.segments[i] = { share = part.amount / total, color = part.color } end
        add(card, name and name[part.text] or part.text, D.Full("gold", part.amount, COIN), nil, stacked and part.color or nil)
    end
end

-- The gold card of a run at the level cap: what the farm is worth. The other ways to measure it are quiet
-- lines, never added to it. Mail, repairs and other spending are in History.
local function farmCard(self, st, active)
    local farm, earned, net = Stats.FarmValue(st), Stats.Earned(st), Stats.NetGold(st)
    local card = { name = D.TEXT.farm.name, icon = W.Icon("gold"), total = D.Full("farm", farm, COIN), lines = {} }
    rateLine(self, card, "gold", nil, "farm")
    addParts(card, D.Parts(st, "farm"), farm, { Items = "Items (vendor)" })
    local function quiet(label, amount, rated)
        return add(card, grey(label), grey(Format.CoinMoney(amount, not rated, COIN)), rated and rateText(amount, active, shortMoney) or nil)
    end
    if ns.db.settings.showAuctionValue and (st.auctionValue or 0) > 0 then
        quiet("At auction prices", Stats.FarmValueAuction(st), true).stack = true
    end
    quiet("Gold earned", earned, true).stack = true
    if net ~= earned then quiet("Net", net) end
    return card
end

function CARDS.gold(self, st, active)
    local g = st.gold
    local any = false
    for _, k in ipairs(Stats.GOLD_SOURCES) do any = any or g[k] ~= 0 end
    local lootValue = st.lootValue or 0
    local auction = ns.db.settings.showAuctionValue and st.auctionValue or 0
    if not any and g.spent == 0 and lootValue == 0 and auction == 0 then return nil end

    if ns.LiveWindow:InFarmRun(self.entry.record) then return farmCard(self, st, active) end

    local earned = D.Amount(st, "gold")
    local card = { name = D.TEXT.gold.name, icon = W.Icon("gold"), total = D.Full("gold", earned, COIN), lines = {} }
    rateLine(self, card, "gold")
    addParts(card, D.Parts(st, "gold"), earned)
    local function aside(label, amount)
        if amount ~= 0 then add(card, grey(label), grey(Format.CoinMoney(amount, false, COIN))) end
    end
    aside("Mail", g.mail)
    aside("Other", g.other)
    local repairs = g.repairs or 0
    aside("Repairs", repairs)
    aside(repairs > 0 and "Other spending" or "Spent", g.spent - repairs)
    local net = Stats.NetGold(st)
    if net ~= earned then add(card, "Net", D.Signed("gold", net)) end
    -- Not part of the gold above: another way to measure the session (see Stats.FarmValue).
    if lootValue > 0 then
        local farm = Stats.FarmValue(st)
        add(card, "Farm value", D.Full("gold", farm, COIN), rateText(farm, active, shortMoney))
    end
    if auction > 0 then
        local farm = Stats.FarmValueAuction(st)
        add(card, "Farm value (auction)", D.Full("gold", farm, COIN),
            rateText(farm, active, shortMoney)).stack = true
    end
    return card
end

function CARDS.jumps(self, st)
    if st.jumps <= 0 then return nil end
    local card = { name = D.TEXT.jumps.name, icon = W.Icon("jumps"), total = Format.Number(st.jumps), lines = {} }
    rateLine(self, card, "jumps")
    add(card, "Best streak", Format.Number(st.jumpStreak))
    local lifetime = ns.Jumps:Mine()
    if lifetime then
        add(card, "Lifetime", Format.Number(lifetime.jumps))
        add(card, "Best ever", Format.Number(lifetime.bestStreak))
    end
    return card
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
-- A frame that leaves the mouse to whatever is under it.
local function plainFrame(name, parent)
    local f = CreateFrame("Frame", name, parent)
    f:EnableMouse(false)
    return f
end

local function makeCard(parent)
    local card = { lines = {}, bar = {} }
    local f = plainFrame(nil, parent)
    card.frame = f
    W.Box(f, "card.fill", "card.border")
    local edge = W.Solid(f, "ARTWORK", "card.iconEdge")
    W.Place(edge, 8, 6, ICON, ICON)
    card.icon = f:CreateTexture(nil, "OVERLAY")
    Theme:TexCoord(card.icon, "chrome.iconCrop")
    W.Place(card.icon, 9, 7, ICON - 2, ICON - 2)
    card.name = W.Text(f, "body", "text.liveTipHeading")
    card.total = W.Text(f, "body", nil, "RIGHT")
    card.rate = W.Text(f, "large")
    W.SetSize(card.rate, 15)
    card.compare = W.Text(f, "body", nil, "RIGHT")
    card.track = W.Solid(f, "ARTWORK", "bars.track")
    for i = 1, SEGMENTS do card.bar[i] = f:CreateTexture(nil, "ARTWORK", nil, 1) end
    card.goalLeft = W.Text(f, "body")
    card.goalRight = W.Text(f, "body", nil, "RIGHT")
    for i = 1, LINES do
        card.lines[i] = {
            label = W.Text(f, "body"),
            value = W.Text(f, "body", nil, "RIGHT"),
            rate = W.Text(f, "body", "text.muted", "RIGHT"),
            square = f:CreateTexture(nil, "ARTWORK"),
        }
    end
    return card
end

function T:Create()
    if self.frame then return self.frame end
    local f = plainFrame("TacoSeshTooltip", UIParent)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:SetWidth(WIDTH)
    -- Amber line, wood, board.
    for i, layer in ipairs({ { "frame.boardEdge", 0 }, { "frame.boardWood", 1 }, { "frame.board", 5 } }) do
        local t = W.Solid(f, "BACKGROUND", layer[1], i - 8)
        t:SetPoint("TOPLEFT", layer[2], -layer[2])
        t:SetPoint("BOTTOMRIGHT", -layer[2], layer[2])
    end
    self.title = W.Text(f, "title", "text.liveTipTitle")
    self.played = W.Text(f, "body", "text.muted", "RIGHT")
    self.sessionLine = W.Text(f, "body", "text.muted")
    self.empty = W.Text(f, "body", "text.body")
    self.hint = W.Text(f, "body", "text.muted")
    self.footer = W.Text(f, "small", "text.muted")
    self.foldHint = W.Text(f, "small", "text.muted")
    self.cards = {}
    for _, key in ipairs(KEYS) do self.cards[key] = makeCard(f) end
    f:Hide()
    self.frame = f
    return f
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- Rows grow with a bigger font than the usual one.
local function rowHeight(fs, base)
    local _, size = fs:GetFont()
    return math.max(base, math.ceil(size or 0) + 3)
end

local function put(fs, text, x, y, width, height)
    fs:SetShown(text ~= nil and width > 0)
    fs:SetText(text or "")
    if width > 0 then W.Place(fs, x, y, width, height) end
end

-- Two texts on one line. The right one takes what it needs and the left one is cut to the rest.
local function pair(left, leftText, right, rightText, x, y, width, height)
    local used = rightText and W.Fit(right, rightText, width - 30) or 0
    put(right, rightText, x + width - used, y, used, height)
    put(left, leftText, x, y, used > 0 and width - used - 6 or width, height)
end

local function hideLine(line)
    for _, region in pairs(line) do region:Hide() end
end

local function drawBar(card, segments, y)
    card.track:SetShown(segments ~= nil)
    if segments then W.Place(card.track, TEXT_X, y, COLUMN, BAR) end
    local x = TEXT_X
    for i, texture in ipairs(card.bar) do
        local part = segments and segments[i]
        local width = part and COLUMN * part.share or 0
        texture:SetShown(width > 0) -- a width of 0 would mean "as big as it likes"
        if width > 0 then
            texture:SetColorTexture(part.color[1], part.color[2], part.color[3])
            W.Place(texture, x, y, width, BAR)
            x = x + width
        end
    end
end

local function drawLines(card, lines, y)
    local column = 0
    for i, data in ipairs(lines) do
        if data.rate then
            local fs = card.lines[i].rate
            column = math.max(column, RATE_MIN, W.Fit(fs, data.rate, RATE_MAX))
        end
    end
    for i, line in ipairs(card.lines) do
        local data = lines[i]
        if not data then
            hideLine(line)
        else
            local height = rowHeight(line.label, ROW)
            local x, width = TEXT_X, COLUMN
            line.square:SetShown(data.color ~= nil)
            if data.color then
                line.square:SetColorTexture(data.color[1], data.color[2], data.color[3])
                W.Place(line.square, x, y + math.floor((height - 7) / 2), 7, 7)
                x, width = x + 12, width - 12
            end
            local rated = data.rate and column + 6 or 0
            local name = data.label
            if data.stack and W.Fit(line.label, name, 1000) + W.Fit(line.value, data.value, 1000) + 6 > width - rated then
                put(line.label, name, x, y, width, height)
                y, name = y + height, nil
            end
            put(line.rate, data.rate, TEXT_X + COLUMN - column, y, data.rate and column or 0, height)
            if name then
                pair(line.label, name, line.value, data.value, x, y, width - rated, height)
            else
                local used = W.Fit(line.value, data.value, width - rated)
                put(line.value, data.value, x + width - rated - used, y, used, height)
            end
            y = y + height
        end
    end
    return y
end

-- Fills a card at `y` from the top of the frame. Returns its height.
local function drawCard(card, data, y)
    card.icon:SetTexture("Interface\\Icons\\" .. data.icon)
    local at = 6
    local height = rowHeight(card.name, ROW)
    pair(card.name, data.name, card.total, data.total, TEXT_X, at, COLUMN, height)
    at = at + height
    height = math.max(rowHeight(card.rate, 18), rowHeight(card.compare, ROW))
    pair(card.rate, data.rate, card.compare, data.compare, TEXT_X, at, COLUMN, height)
    at = at + height
    drawBar(card, data.segments, at + 3)
    if data.segments then at = at + 3 + BAR + 2 end
    if data.left or data.right then
        height = rowHeight(card.goalLeft, ROW)
        pair(card.goalLeft, data.left, card.goalRight, data.right, TEXT_X, at, COLUMN, height)
        at = at + height
    else
        card.goalLeft:Hide()
        card.goalRight:Hide()
    end
    at = drawLines(card, data.lines, at)
    local total = math.max(at + 6, ICON + 12)
    W.Place(card.frame, PAD, y, INNER, total)
    return total
end

-- Below the window, or above it when there is no room below.
function T:Anchor()
    local f, owner = self.frame, self.owner
    local bottom = owner.GetBottom and owner:GetBottom()
    local below = not bottom
        or bottom * owner:GetEffectiveScale() >= (self.height + CARD_GAP) * f:GetEffectiveScale()
    f:ClearAllPoints()
    if below then
        f:SetPoint("TOP", owner, "BOTTOM", 0, -CARD_GAP)
    else
        -- Clear of a title plate that rises above the window.
        local rise = (ns.LiveWindow.rise or 0) * owner:GetEffectiveScale() / f:GetEffectiveScale()
        f:SetPoint("BOTTOM", owner, "TOP", 0, CARD_GAP + rise)
    end
end

function T:Draw()
    local session = ns.Session and ns.Session:Current()
    if not session then return false end
    -- What the window shows: the session, or the run that is on.
    local record = ns.LiveWindow:Shown(session)
    local run = record ~= session and record or nil
    -- A rename, or a wing that becomes known, changes which runs it is compared with.
    local place = run and D.Place(run) or nil
    if not self.entry or self.entry.record ~= record or (place and not D.SamePlace(self.place, place)) then
        self.entries, self.peers, self.place = D.Entries(ns.char, true), {}, place
        for _, e in ipairs(self.entries) do
            if e.record == record then self.entry = e break end
        end
    end

    local y = 14
    local height = math.max(rowHeight(self.title, 18), rowHeight(self.played, ROW))
    local deaths = Format.Deaths(record.stats.deaths)
    local title = run and run.name or "Taco Sesh"
    local played = "Played " .. Format.Played(record) .. (deaths and ", " .. deaths or "")
    -- A run's name keeps its line when the two don't fit beside each other.
    if run and W.Fit(self.title, title, 1000) + W.Fit(self.played, played, 1000) + 6 > INNER then
        put(self.title, title, PAD, y, INNER, height)
        y = y + height
        put(self.played, played, PAD, y, INNER, rowHeight(self.played, ROW))
        y = y + rowHeight(self.played, ROW)
    else
        pair(self.title, title, self.played, played, PAD, y, INNER, height)
        y = y + height
    end
    height = rowHeight(self.sessionLine, ROW)
    put(self.sessionLine, run and "Session played " .. Format.Played(session) or nil, PAD, y, run and INNER or 0, height)
    y = y + (run and height or 0) + 4

    local shown = 0
    for _, key in ipairs(KEYS) do
        local card = self.cards[key]
        local data = CARDS[key](self, record.stats, Stats.Active(record))
        card.frame:SetShown(data ~= nil)
        if data then
            y = y + drawCard(card, data, y) + CARD_GAP
            shown = shown + 1
        end
    end

    local empty = shown == 0
    height = rowHeight(self.empty, ROW)
    put(self.empty, empty and "Nothing earned yet" or nil, PAD, y + 4, empty and INNER or 0, height)
    put(self.hint, empty and "Numbers show up as you play." or nil, PAD, y + 4 + height, empty and INNER or 0, height)
    if empty then y = y + 4 + 2 * height end

    y = y + 4
    height = rowHeight(self.footer, 13)
    put(self.footer, "Click for history, right-click for options", PAD, y, INNER, height)
    -- A second line about the run. The compact view hides the badge, so there is no boss list to fold.
    local run, second = ns.Session:ActiveRun(), nil
    if run and run.kind == "manual" then
        second = run.paused and "Run paused. Click its name to rename it" or "Click the run's name to rename it"
    elseif ns.LiveWindow.bosses ~= nil and not ns.db.settings.live.compact then
        second = (run and run.paused and "Run paused. Click its name to %s its bosses"
            or run and run.kind == "raid" and "Click the raid's name to %s its bosses"
            or "Click the dungeon's name to %s its bosses"):format(ns.db.settings.live.bossesFolded and "show" or "hide")
    elseif run and run.paused then
        second = "Run paused"
    end
    self.foldHint:SetShown(second ~= nil)
    if second then
        y = y + height
        put(self.foldHint, second, PAD, y, INNER, height)
    end
    self.height = y + height + 12
    self.frame:SetHeight(self.height)
    self:Anchor()
    return true
end

function T:Show(owner)
    self:Create()
    self.owner, self.entry = owner, nil
    self.frame:SetShown(self:Draw())
end

function T:Refresh()
    if self.frame and self.frame:IsShown() then self:Draw() end
end

ns:On("THEME_CHANGED", function() T:Refresh() end)

function T:Hide()
    if not self.frame then return end
    self.frame:Hide()
    self.entry, self.entries, self.peers, self.place = nil, nil, nil, nil
end
