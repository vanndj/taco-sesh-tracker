-- Taco Sesh Tracker: small movable window with live session stats.
-- Layout ("Hero bar"): header, optional run badge with the dungeon's bosses, one big number with its bar, then a row
-- for each other stat that was earned (honor, reputation, gold), then kills, deaths and loot, with
-- how much of the loot was notable after it, or on the right how the session's battlegrounds went.
-- The big number follows the play: honor in a battleground, XP while leveling, farm value in a run at max
-- level and gold outside one. The right-click menu can pin one instead. A battleground that pays reputation shows
-- two, honor and reputation, each with its own bar. The button at the top right
-- minimizes it to two lines, the compact view.
local _, ns = ...
local LW = ns:NewModule("LiveWindow")

local Stats, Format, Theme = ns.Stats, ns.Format, ns.Theme

-- Inline icon, cropped to hide the icon's built-in border.
local function icon(path)
    return "|TInterface\\Icons\\" .. path .. ":12:12:0:0:64:64:5:59:5:59|t "
end

LW.HERO_CHOICES = {
    { key = "auto", text = "Automatic" },
    { key = "xp", text = "XP" },
    { key = "gold", text = "Gold" },
    { key = "honor", text = "Honor" },
    { key = "rep", text = "Reputation" },
    { key = "farm", text = "Farm value" },
    { key = "auction", text = "Farm value (auction)" },
}

local WIDTH, PAD, ROW = 220, 8, 14
local MINIMIZE_SIZE = 14 -- the minimize button, at the right end of the header
local HEADER_GAP = 4 -- the least left between the title and what is right of it
local NOTABLE_GAP = 6 -- between the loot count and the notable loot
local BUTTON_SIZE = 14 -- play, pause and stop (UI/RunButtons.lua)
local PLAY_ROOM = BUTTON_SIZE + 3 -- play, left of the clock
local RUN_ROOM = 2 * BUTTON_SIZE + 2 -- pause and stop, at the right end of the run's line
local DOUBLE_CLICK = 0.4 -- seconds after a run button that a second click means nothing to the window
local GRIP_ROOM = 6 -- the compact view's buttons stay this far left of the side pad, clear of the size grip
local KEEP_NAME = 6 -- letters of a run's name its line keeps before something else goes, first the word "Paused"
-- The pad left and right of the rows, which a theme's art may widen (see ApplyArt).
local SIDE = PAD

-- Icons and color codes from the theme, read again when it changes.
local PIN, GREEN, RED, GREY, YELLOW, AMBER, TEAL, PAUSE
local function loadTheme()
    LW.ICONS = {}
    for _, key in ipairs({ "clock", "kills", "deaths", "loot", "rep" }) do LW.ICONS[key] = icon(Theme:String("chrome.icons." .. key) or "") end
    PIN = " |A:" .. (Theme:String("chrome.pinAtlas") or "") .. ":12:12|a"
    GREEN, RED, GREY = Theme:Code("semantic.positive"), Theme:Code("semantic.negative"), Theme:Code("text.liveMuted")
    YELLOW, AMBER, TEAL = Theme:Code("semantic.partial"), Theme:Code("semantic.capLive"), Theme:Code("semantic.maxed")
    PAUSE = Theme:Code("controls.pauseIcon")
end
loadTheme()

local function settings()
    return ns.db.settings.live
end

local function signedCoins(v)
    return (v < 0 and RED or GREEN) .. Format.CoinMoney(v, true) .. "|r"
end

local function signed(n)
    return (n < 0 and RED or GREEN) .. Format.Signed(n) .. "|r"
end

---------------------------------------------------------------------------
-- Values
---------------------------------------------------------------------------
-- The record the window's numbers are about: the run while one is on, paused or not, and otherwise,
-- or in a battleground, the session `s` (the current one when left out).
function LW:Shown(s)
    local run = ns.Session:ActiveRun()
    if ns.Session.CanPause(run) then return run end
    return s or ns.Session:Current()
end

-- Whether a Big number choice has something to show in `s`, a session or a run. The menu greys the rest.
function LW:PinUsable(key, s)
    if key == "xp" then return not (ns.Attribution and ns.Attribution:IsMaxLevel()) end
    if not s and (key == "honor" or key == "rep" or key == "farm" or key == "auction") then return false end
    if key == "honor" then return s.stats.honor > 0 end
    if key == "rep" then return Stats.TopRep(s.stats) ~= nil end
    if key == "farm" then return Stats.FarmValue(s.stats) ~= nil end
    if key == "auction" then return ns.db.settings.showAuctionValue == true and Stats.FarmValueAuction(s.stats) ~= nil end
    return key == "gold" or key == "auto"
end

-- Whether farm value is what `s` is about: it is the run that is on, not a battleground, at the level cap,
-- and its loot's value is recorded.
function LW:InFarmRun(s)
    if not s or s ~= ns.Session:ActiveRun() or not ns.Session.CanPause(s) then return false end
    return ns.Attribution ~= nil and ns.Attribution:IsMaxLevel() and Stats.FarmValue(s.stats) ~= nil
end

-- Which stat is the big number: "xp", "gold", "honor", "rep", "farm" or "auction", and whether a pin chose it.
-- A pin with nothing to show falls back to automatic; the setting is kept.
function LW:HeroStat(s)
    local pin = settings().hero
    local maxLevel = ns.Attribution and ns.Attribution:IsMaxLevel()
    if pin ~= "auto" and self:PinUsable(pin, s) then return pin, true end
    if ns.Session:InBattleground() then return "honor", false end
    if self:InFarmRun(s) then return "farm", false end
    return maxLevel and "gold" or "xp", false
end

-- XP progress and rate for the current level, or nil at max level.
function LW:XPInfo(s)
    if ns.Attribution and ns.Attribution:IsMaxLevel() then return nil end
    local xp, xpMax = UnitXP("player") or 0, UnitXPMax("player") or 0
    local rate = Stats.PerHour(Stats.TotalXP(s.stats), Stats.Active(s))
    local ttl
    if rate and rate > 0 then ttl = math.max(0, xpMax - xp) / rate * 3600 end
    return { xp = xp, xpMax = xpMax, rate = rate, ttl = ttl, nextLevel = (UnitLevel("player") or 0) + 1 }
end

-- Fills one of the two bars (1 or 2).
function LW:SetBar(i, value, size, color, text)
    local bar, fs = self.bars[i], self.bars[i].text
    bar:SetMinMaxValues(0, math.max(1, size))
    bar:SetValue(value)
    bar:SetStatusBarColor(color[1], color[2], color[3])
    fs:SetWidth(0)
    fs:SetText(text)
end

-- Fills a bar with a faction's standing. `p` is { reaction, label, into, size, nextLabel }.
function LW:SetStandingBar(i, name, p)
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[p.reaction]
    local color = c and { c.r, c.g, c.b } or Theme:RGB("bars.standing")
    if not p.nextLabel then
        self:SetBar(i, 1, 1, color, name .. ": " .. p.label)
    else
        self:SetBar(i, p.into, p.size, color, name .. ": " .. Format.Progress(p.into, p.size))
    end
    -- A long faction name: give up the percentage first, then cut the end.
    local fs, room = self.bars[i].text, WIDTH - 2 * PAD - 4
    if p.nextLabel and (fs:GetStringWidth() or 0) > room then
        fs:SetText(name .. ": " .. Format.Progress(p.into, p.size, false))
    end
    if (fs:GetStringWidth() or 0) > room then fs:SetWidth(room) end
end

local function standingOf(id)
    local reaction, label, into, size, nextLabel = ns.Reputation:Progress(id)
    return reaction and { reaction = reaction, label = label, into = into, size = size, nextLabel = nextLabel } or nil
end

-- A rate as text; a loss is red.
local function rateNumber(rate, fmt)
    local text = Format.Rate(rate, fmt or Format.Number)
    return rate and rate < 0 and (RED .. text .. "|r") or text
end

-- Gold needs two numbers and two coins, so it is set smaller than the single-number stats.
local HERO_SIZE, GOLD_SIZE, GOLD_COIN = 20, 14, 11

local function heroCoins(copper)
    return Format.CoinMoney(copper, false, GOLD_COIN)
end

-- One function per big number. Each fills the number, the figure on its right and the bar,
-- and returns the pieces shown under it, top to bottom: "bar1", "bar2" or a row's name.
local HERO = {}

function HERO.xp(self, s, L)
    local info = self:XPInfo(s)
    L.hero:SetText(Format.Rate(info.rate, Format.Number))
    L.heroUnit:SetText("XP / hr")
    L.ttlLabel:SetText("to level " .. info.nextLevel)
    L.ttl:SetText(info.ttl and Format.Duration(info.ttl) or Format.NONE)
    self:SetBar(1, info.xp, info.xpMax, Theme:RGB("bars.xp"), Format.Progress(info.xp, info.xpMax))
    return { "bar1" }
end

function HERO.gold(_, s, L)
    local net = Stats.NetGold(s.stats)
    L.hero:SetText(Format.Rate(Stats.PerHour(Stats.Earned(s.stats), Stats.Active(s)), heroCoins))
    L.heroUnit:SetText("gold / hr")
    L.ttlLabel:SetText("net")
    L.ttl:SetText(signedCoins(net))
    return {}
end

-- What a farm value is made of: looted coin, with quest gold when there is any, and the looted `items`. The two
-- add up to the total above them. A row too long is shortened: the amounts first, then the label.
local function setSplitRow(s, L, items)
    local gold = s.stats.gold
    local function fill(fmt, label)
        L.coin:SetText(GREY .. label .. "|r " .. fmt(gold.loot + gold.quest))
        L.items:SetText(GREY .. "Items|r " .. fmt(items))
        return (L.coin:GetStringWidth() or 0) + 6 + (L.items:GetStringWidth() or 0) <= WIDTH - 2 * PAD
    end
    local function short(v) return ns.HistoryData.Short("gold", v) end
    if gold.quest == 0 then return fill(Format.CoinMoney, "Coin") or fill(short, "Coin") end
    return fill(Format.CoinMoney, "Coin + quests") or fill(short, "Coin + quests") or fill(short, "Coin+quests") or fill(short, "+ quests")
end

-- The rate and the total share a line: too wide, the rate is shortened first, then the total and the `brief` unit.
local function farmHero(s, L, value, pinned, unit, brief, label)
    local rate = Stats.PerHour(value, Stats.Active(s))
    local function short(v) return ns.HistoryData.Short("gold", v) end
    local function fill(rateFormat, totalFormat, text)
        L.hero:SetText(Format.Rate(rate, rateFormat))
        L.heroUnit:SetText(text)
        L.ttl:SetText(totalFormat(value))
        local right = math.max(L.ttl:GetStringWidth() or 0, L.ttlLabel:GetStringWidth() or 0)
        return (L.hero:GetStringWidth() or 0) + 4 + (L.heroUnit:GetStringWidth() or 0) + (pinned and 16 or 0) + 6 + right <= WIDTH - 2 * PAD
    end
    L.ttlLabel:SetText(label)
    return fill(heroCoins, Format.CoinMoney, unit) or fill(short, Format.CoinMoney, unit) or fill(short, short, unit) or fill(short, short, brief)
end

-- Looted coin, quest gold and looted items at vendor price. In a run at the cap its parts take the place of
-- the gold row; pinned anywhere else, gold itself stays in its row below.
function HERO.farm(self, s, L, pinned)
    farmHero(s, L, Stats.FarmValue(s.stats), pinned, "farm / hr", "farm / hr", "farm value")
    if not self:InFarmRun(s) then return {} end
    setSplitRow(s, L, s.stats.lootValue)
    return { "split" }
end

-- The same with the items at auction price. The row says at what they were counted, so it is always there.
function HERO.auction(_, s, L, pinned)
    farmHero(s, L, Stats.FarmValueAuction(s.stats), pinned, "auction / hr", "AH / hr", "at auction")
    setSplitRow(s, L, s.stats.auctionValue)
    return { "split" }
end

-- Fills the first bar with the honor held. Returns whether it could be read, whether it's
-- full, and the time until it is.
local function setHonorBar(self, rate)
    local held, cap = ns.Honor:Cap()
    if not held then return false, false, Format.NONE end
    local full = held >= cap
    self:SetBar(1, held, cap, Theme:RGB(full and "bars.honorCapped" or "bars.honor"), Format.Progress(held, cap))
    return true, full, Format.TimeLeft(cap - held, rate)
end

function HERO.honor(self, s, L)
    local rate = Stats.PerHour(s.stats.honor, Stats.Active(s))
    L.hero:SetText(Format.Rate(rate, Format.Number))
    L.heroUnit:SetText("honor / hr")
    L.gained:SetText(GREY .. "Gained|r " .. signed(s.stats.honor))
    local kills = s.stats.honorKills
    L.gainedInfo:SetText(Format.Number(kills) .. GREY .. (kills == 1 and " honorable kill|r" or " honorable kills|r"))

    local readable, full, time = setHonorBar(self, rate)
    L.ttlLabel:SetText(full and "cap reached" or "to cap")
    L.ttl:SetText(full and (AMBER .. "Spend it|r") or time)
    return readable and { "bar1", "gained" } or { "gained" }
end

function HERO.rep(self, s, L)
    local top = Stats.TopRep(s.stats)
    local rate = Stats.PerHour(top.net, Stats.Active(s))
    L.hero:SetText(rateNumber(rate))
    L.heroUnit:SetText("rep / hr")
    L.gained:SetText(GREY .. (top.net < 0 and "Lost" or "Gained") .. "|r " .. signed(top.net))

    local p = standingOf(top.id)
    L.gainedInfo:SetText(p and (GREY .. p.label .. "|r") or "")
    if not p then
        L.ttlLabel:SetText("standing")
        L.ttl:SetText(Format.NONE)
        return { "gained" }
    end
    L.ttlLabel:SetText(p.nextLabel and ("to " .. p.nextLabel) or "standing")
    L.ttl:SetText(p.nextLabel and Format.TimeLeft(p.size - p.into, rate) or (TEAL .. p.label .. "|r"))
    self:SetStandingBar(1, top.name, p)
    return { "bar1", "gained" }
end

local function honorText(s)
    local kills = s.stats.honorKills
    return "Honor " .. signed(s.stats.honor) .. (kills > 0 and ("  " .. Format.Number(kills) .. GREY .. " HK|r") or "")
end

-- Honor and one faction as equal big numbers, for a battleground that pays reputation.
-- `faction` comes from the match; its totals are the session's, like the honor beside it.
function HERO.pair(self, s, L, pinned, faction)
    local e = s.stats.rep[faction.id]
    local net = e and e.net or 0
    local honorRate, repRate = Stats.PerHour(s.stats.honor, Stats.Active(s)), Stats.PerHour(net, Stats.Active(s))
    L.heroUnit:SetText("honor / hr")
    L.hero2Unit:SetText("rep / hr")
    local function numbers(fmt)
        L.hero:SetText(Format.Rate(honorRate, fmt))
        L.hero2:SetText(rateNumber(repRate, fmt))
    end
    numbers(Format.Number)
    local width = 4 + 4 + 8 + (pinned and 16 or 0) -- the gaps, and the pin
    for _, fs in ipairs({ L.hero, L.heroUnit, L.hero2, L.hero2Unit }) do width = width + (fs:GetStringWidth() or 0) end
    if width > WIDTH - 2 * PAD then numbers(Format.Short) end -- too wide: shorten both

    local pieces = {}
    local readable, full, time = setHonorBar(self, honorRate)
    if readable then pieces[1] = "bar1" end
    L.pairHonor:SetText(honorText(s))
    L.pairCap:SetText(full and (AMBER .. "cap reached|r") or (GREY .. "cap|r " .. time))
    pieces[#pieces + 1] = "pairHonor"

    local p = standingOf(faction.id)
    if p then
        self:SetStandingBar(2, faction.name, p)
        pieces[#pieces + 1] = "bar2"
    end
    L.pairRep:SetText("Rep " .. signed(net))
    if not p then
        L.pairNext:SetText(Format.NONE)
    elseif p.nextLabel then
        L.pairNext:SetText(GREY .. p.nextLabel .. "|r " .. Format.TimeLeft(p.size - p.into, repRate))
    else
        L.pairNext:SetText(TEAL .. p.label .. "|r")
    end
    pieces[#pieces + 1] = "pairRep"
    return pieces
end

-- The faction shown beside honor: the match's own, once it has paid any reputation.
local function pairFaction(hero)
    if hero ~= "honor" or not ns.Session:InBattleground() then return nil end
    return Stats.TopRep(ns.Session:ActiveRun().stats)
end

-- The rows for stats that aren't the big number.
local function setHonorRow(s, L)
    L.honor:SetText(icon(Format.PvPIcon()) .. honorText(s))
    L.honorRate:SetText(Format.Rate(Stats.PerHour(s.stats.honor, Stats.Active(s)), Format.Number) .. GREY .. "/hr|r")
end

local function setRepRow(s, L, top)
    L.repRate:SetText(rateNumber(Stats.PerHour(top.net, Stats.Active(s))) .. GREY .. "/hr|r")
    L.repNet:SetText(signed(top.net))
    L.repName:SetWidth(0)
    L.repName:SetText(LW.ICONS.rep .. top.name)
    -- The name gives way to the numbers; the client ends a cut text with "...".
    local room = WIDTH - 2 * PAD - 12 - (L.repNet:GetStringWidth() or 0) - (L.repRate:GetStringWidth() or 0)
    if (L.repName:GetStringWidth() or 0) > room then L.repName:SetWidth(math.max(20, room)) end
end

local function setGoldRow(s, L)
    local net = Stats.NetGold(s.stats)
    L.gold:SetText(Format.Rate(Stats.PerHour(Stats.Earned(s.stats), Stats.Active(s)), Format.CoinMoney) .. GREY .. "/hr|r")
    L.net:SetText(GREY .. "Net|r " .. signedCoins(net))
end

-- Deaths beside the kills, once there are any, and the loot after them.
local function setDeaths(s, L)
    local deaths = s.stats.deaths or 0
    L.deaths:SetText(deaths > 0 and (LW.ICONS.deaths .. Format.Number(deaths)) or "")
    L.loot:ClearAllPoints()
    L.loot:SetPoint("LEFT", deaths > 0 and L.deaths or L.kills, "RIGHT", deaths > 0 and 8 or 12, 0)
end

-- The last text of the bottom row: how the matches went while the newest run is a battleground, at
-- the right end, otherwise the notable loot, after the loot count. Layout places it.
local function setNotable(s, L)
    local newest = s.runs and s.runs[#s.runs] -- a run has none
    local matches = newest and newest.kind == "battleground" and Stats.Matches(s.runs)
    LW.notableBesideLoot = not matches or matches.played == 0
    if LW.notableBesideLoot then
        local notable = #s.stats.loot.notable
        L.notable:SetText(notable > 0 and (GREEN .. notable .. " notable|r") or "")
        return
    end
    L.notable:SetText(Format.Matches(matches, " ", GREY))
    local used = 30 -- the gaps between the texts
    for _, fs in ipairs({ L.kills, L.deaths, L.loot, L.notable }) do used = used + (fs:GetStringWidth() or 0) end
    if used > WIDTH - 2 * PAD then -- too wide: "12-10", and the draws when there are any
        L.notable:SetText(GREEN .. matches.win .. "|r-" .. RED .. matches.loss .. "|r" .. (matches.draw > 0 and ("-" .. matches.draw) or ""))
    end
end

function LW:SetHeroSize(size)
    if self.heroSize == size then return end
    self.heroSize = size
    Theme:FontSize(self.lines.hero, size, "text.heroFlags")
end

-- The clock, and left of it "AFK" while the player is, or how much of the session they were. That
-- last note goes when the header leaves no room for it; the tooltip has it too.
local function setTime(s, L)
    local clock = LW.ICONS.clock .. Format.Duration(s.played)
    if ns.Session:IsAway() then
        L.time:SetText(AMBER .. "AFK|r  " .. clock)
        return
    end
    local away = Format.Away(s)
    L.time:SetText((away and (GREY .. away .. "|r  ") or "") .. clock)
    -- A theme's art may put the header on a plate above the row.
    local art = Theme:ArtSpec("frame.liveArt")
    local plate = art and type(art.title) == "table" and Theme.POINTS[art.title.point]
    local room = WIDTH - 2 * PAD - HEADER_GAP - LW.compactButton.size - 3
        - (plate and 0 or L.header:GetStringWidth() or 0)
    if not ns.Session:ActiveRun() then room = room - PLAY_ROOM end
    if away and (L.time:GetStringWidth() or 0) > room then L.time:SetText(clock) end
end

-- Fills every text. Returns the pieces under the big number (see HERO) and whether it is a pair.
function LW:SetTexts(s)
    local L = self.lines
    L.header:SetText("Taco Sesh")
    setTime(s, L)
    s = self:Shown(s) -- the clock is the session's; all below it may be a run's

    local hero, pinned = self:HeroStat(s)
    local faction = pairFaction(hero)
    self:SetHeroSize((hero == "gold" or hero == "farm" or hero == "auction") and GOLD_SIZE or HERO_SIZE)
    local pieces = HERO[faction and "pair" or hero](self, s, L, pinned, faction)
    if pinned then L.heroUnit:SetText(L.heroUnit:GetText() .. PIN) end

    if hero ~= "honor" and Stats.HasHonor(s.stats) then
        setHonorRow(s, L)
        pieces[#pieces + 1] = "honor"
    end
    local top = hero ~= "rep" and not faction and Stats.TopRep(s.stats)
    if top then
        setRepRow(s, L, top)
        pieces[#pieces + 1] = "rep"
    end
    if hero ~= "gold" and pieces[1] ~= "split" then
        setGoldRow(s, L)
        pieces[#pieces + 1] = "gold"
    end

    local loot = s.stats.loot
    local blows = s.stats.killingBlows
    L.kills:SetText(LW.ICONS.kills .. Format.Number(s.stats.kills)
        .. (blows > 0 and ("  " .. Format.Number(blows) .. GREY .. " KB|r") or ""))
    L.loot:SetText(LW.ICONS.loot .. Format.Number(loot.count))
    setDeaths(s, L)
    setNotable(s, L)
    return pieces, faction ~= nil
end

---------------------------------------------------------------------------
-- Layout. Rows below a hidden piece (run badge, bar, stat rows) move up.
---------------------------------------------------------------------------
local function place(region, y)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", SIDE, y)
end

local function placeRight(region, y)
    region:ClearAllPoints()
    region:SetPoint("TOPRIGHT", -SIDE, y)
end

local function span(region, y, inset)
    inset = inset or 0
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", SIDE - inset, y)
    region:SetPoint("TOPRIGHT", -SIDE + inset, y)
end

local function number(v, default)
    if type(v) == "number" then return v end
    return default
end

-- Puts the notable loot after the loot count, cut to its number when the row has no room for the
-- word, or the match record at the right end. Comes after ApplyArt, which sets the sizes.
function LW:PlaceNotable(y)
    local L = self.lines
    if not self.notableBesideLoot then return placeRight(L.notable, y) end
    L.notable:ClearAllPoints()
    L.notable:SetPoint("LEFT", L.loot, "RIGHT", NOTABLE_GAP, 0)
    local deaths = L.deaths:GetStringWidth() or 0
    local used = (L.kills:GetStringWidth() or 0) + (deaths > 0 and 8 + deaths + 8 or 12)
        + (L.loot:GetStringWidth() or 0) + NOTABLE_GAP + (L.notable:GetStringWidth() or 0)
    local word = L.notable:GetText() -- the client gives nil for no text
    if word and used > self.width - 2 * SIDE then
        L.notable:SetText((word:gsub(" notable", "")))
    end
end

-- Sizes the window by the theme's art (frame.liveArt), or by the plain numbers when it has none
-- or it can't be drawn. Returns the room the layout leaves: { top, gap, below, bottom, title }.
function LW:ApplyArt()
    local f, L = self.frame, self.lines
    local art = Theme:ArtSpec("frame.liveArt")
    local title = art and type(art.title) == "table" and art.title or {}
    local width = art and number(art.width, WIDTH) or WIDTH
    if width <= 0 then width = WIDTH end
    if width ~= self.width then
        f:SetWidth(width)
        self.width = width
    end
    local rise = art and number(art.rise, 0) or 0
    if f.SetClampRectInsets and rise ~= self.rise then
        f:SetClampRectInsets(0, 0, rise, 0)
        f:SetHitRectInsets(0, 0, -rise, 0) -- what rises above the window drags it too
        self.rise = rise
    end
    -- Only a theme with art changes the header's size, so the others never touch it.
    local size = number(title.size, self.headerBase)
    if size <= 0 then size = self.headerBase end
    if size ~= self.headerSize then
        Theme:FontSize(L.header, size)
        self.headerSize = size
    end
    SIDE = art and number(art.side, PAD) or PAD
    return {
        top = art and number(art.top, PAD) or PAD, gap = art and number(art.gap, 0) or 0,
        below = art and number(art.below, 0) or 0, bottom = art and number(art.bottom, 0) or 0,
        title = Theme.POINTS[title.point] and title or nil,
    }
end

-- The header on its row, or where the art puts it.
local function placeHeader(L, frame, look, y)
    local title = look.title
    if not title then return place(L.header, y) end
    L.header:ClearAllPoints()
    L.header:SetPoint(title.point, frame, Theme.POINTS[title.relPoint] and title.relPoint or title.point,
        number(title.x, 0), number(title.y, 0))
end

-- The first `n` letters of a name. UTF-8: a letter can be several bytes.
local function firstLetters(name, n)
    local out = {}
    for letter in name:gmatch("[^\128-\191][\128-\191]*") do
        out[#out + 1] = letter
        if #out == n then break end
    end
    return table.concat(out)
end

-- The run badge. A battleground shows how it went once it is over, and has no buttons. With a boss list
-- it has a fold arrow and a count instead of the run's icon. The name gives way to what is right of it,
-- and when a pause leaves too little of the name, the word "Paused" goes: the amber time says it too.
function LW:SetBadge(run, list)
    local L = self.lines
    local folded = settings().bossesFolded
    local buttons, time = ns.Session.CanPause(run), Format.Duration(run.played)
    L.runTime:SetText(run.paused and (PAUSE .. "Paused " .. time .. "|r") or time)
    L.runTime:ClearAllPoints()
    L.runTime:SetPoint("RIGHT", buttons and -(3 + RUN_ROOM) or -3, 0) -- its buttons go right of it
    L.run:ClearAllPoints()
    L.run:SetPoint("LEFT", list and 14 or 3, 0)
    self.foldOpen:SetShown(list ~= nil and not folded)
    self.foldClosed:SetShown(list ~= nil and folded == true)
    local result = not list and Format.Result(run, GREY) or ""
    L.runCount:SetShown(list ~= nil or result ~= "")
    if not list and not buttons then
        L.runCount:SetText(result)
        L.run:SetWidth(0)
        L.run:SetText(Format.RunIcon(run.kind) .. run.name)
        return
    end
    local used = (list and 14 + 8 or 3 + 4) + 3 + (buttons and RUN_ROOM or 0) -- all but the texts
    if list then
        local full = list.total and list.total > 0 and list.killed >= list.total
        L.runCount:SetText((full and GREEN or YELLOW) .. list.killed .. (list.total and "/" .. list.total or "") .. "|r")
        used = used + (L.runCount:GetStringWidth() or 0) + 8
    else
        L.runCount:SetText("")
    end
    local sign = list and "" or Format.RunIcon(run.kind)
    local function room() return WIDTH - 2 * PAD + 4 - used - (L.runTime:GetStringWidth() or 0) end
    if run.paused then
        local short = firstLetters(run.name, KEEP_NAME)
        L.run:SetWidth(0)
        L.run:SetText(sign .. short .. (short ~= run.name and "..." or ""))
        if (L.run:GetStringWidth() or 0) > room() then L.runTime:SetText(PAUSE .. time .. "|r") end
    end
    local width = ns.Widgets.Fit(L.run, sign .. (run.paused and (GREY .. run.name .. "|r") or run.name), math.max(20, room()))
    if run.kind == "manual" then
        self.nameButton:ClearAllPoints()
        self.nameButton:SetPoint("LEFT", self.badge, "LEFT", 0, 0)
        self.nameButton:SetSize(width + 3, 16)
    end
end

local function shortGold(c)
    return c == 0 and "0g" or ns.HistoryData.Short("gold", c)
end

-- The big number's rate as short text for the compact view. Formats: "14.8k XP/hr", "12g/hr"
-- (money as History shows it over its bars, "0g/hr" for nothing), "320 honor/hr", "45 rep/hr",
-- "23g farm/hr", "31g auction/hr". "—" when there is no rate yet. A pair counts as honor.
function LW:CompactRate(s)
    local hero = self:HeroStat(s)
    local st = s.stats
    local rate, suffix, fmt
    if hero == "xp" then
        rate, suffix, fmt = Stats.PerHour(Stats.TotalXP(st), Stats.Active(s)), " XP/hr", Format.Short
    elseif hero == "gold" then
        rate, suffix, fmt = Stats.PerHour(Stats.Earned(st), Stats.Active(s)), "/hr", shortGold
    elseif hero == "honor" then
        rate, suffix, fmt = Stats.PerHour(st.honor, Stats.Active(s)), " honor/hr", Format.Short
    elseif hero == "farm" then
        rate, suffix, fmt = Stats.PerHour(Stats.FarmValue(st), Stats.Active(s)), " farm/hr", shortGold
    elseif hero == "auction" then
        rate, suffix, fmt = Stats.PerHour(Stats.FarmValueAuction(st), Stats.Active(s)), " auction/hr", shortGold
    else
        local top = Stats.TopRep(st)
        rate, suffix, fmt = top and Stats.PerHour(top.net, Stats.Active(s)), " rep/hr", Format.Short
    end
    if rate == nil then return Format.NONE end
    local text = Format.Rate(rate, fmt) .. suffix
    return rate < 0 and (RED .. text .. "|r") or text
end

-- The title, and at the right end of its row the minimize button with the clock left of it. The
-- button's place is the same in both views.
function LW:PlaceHeader(look, y)
    local L, button = self.lines, self.compactButton
    placeHeader(L, self.frame, look, y)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", -SIDE, y + math.floor((button.size - 10) / 2)) -- centered on the text
    L.time:ClearAllPoints()
    L.time:SetPoint("TOPRIGHT", -SIDE - button.size - 3, y)
end

-- Header plus one line: the run (name, boss count, time) and the rate, or just the rate.
function LW:LayoutCompact(hasRun)
    local L = self.lines
    local look = self:ApplyArt()
    local y = -look.top
    self:PlaceHeader(look, y)
    self:PlacePlayButton(not hasRun)
    y = y - ROW - look.gap
    self.badge:Hide()
    ns.BossList:Draw(self.frame, nil, y, SIDE, WIDTH - 2 * PAD)
    for _, name in ipairs({ "hero", "heroUnit", "hero2", "hero2Unit", "ttlLabel", "ttl", "kills", "deaths", "loot", "notable" }) do
        L[name]:Hide()
    end
    for _, bar in ipairs(self.bars) do bar:Hide() end
    for _, row in pairs(self.rows) do
        for _, region in ipairs(row) do region:Hide() end
    end
    self.divider:Hide()
    Theme:Skin(self.frame, "divider", nil, self.dividerPlain, self.divider)
    self.visibleRows = {}

    local rate = self:CompactRate(self:Shown())
    local left, right = L.compactLeft, L.compactRight
    local buttons = hasRun and ns.Session.CanPause(self.run)
    local room = buttons and RUN_ROOM + GRIP_ROOM or 0 -- the run's buttons, right of the rate
    place(left, y)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", -SIDE - room, y)
    right:Show(); left:Show()
    self:PlaceRunButtons(buttons and self.run or nil, y)
    if hasRun then
        local run, list = self.run, self.bosses
        right:SetText(rate)
        local count = ""
        if list then
            local full = list.total and list.total > 0 and list.killed >= list.total
            count = " " .. (full and GREEN or YELLOW) .. list.killed .. (list.total and "/" .. list.total or "") .. "|r"
        else
            local result = Format.Result(run, GREY)
            if result ~= "" then count = " " .. result end
        end
        local paused = run.paused
        local time = Format.Duration(run.played)
        local tail = count .. "  " .. (paused and (PAUSE .. "Paused " .. time .. "|r") or time)
        local color, close = paused and GREY or "", paused and "|r" or ""
        local max
        local function over() return (left:GetStringWidth() or 0) > max end
        -- The name gives way: cut it until the line fits, ending with "...". Returns what is left of it.
        local function fit(keep)
            local name, dots = run.name, ""
            local letters = select(2, name:gsub("[^\128-\191]", "")) -- UTF-8: a letter can be several bytes
            max = WIDTH - 2 * PAD - 6 - (right:GetStringWidth() or 0) - room
            left:SetWidth(0)
            left:SetText(color .. name .. close .. tail)
            while over() and letters > keep do
                name, dots, letters = name:gsub("[^\128-\191][\128-\191]*$", ""), "...", letters - 1
                left:SetText(color .. name .. dots .. close .. tail)
            end
            return color .. name .. dots .. close
        end
        local name = fit(buttons and KEEP_NAME or 1)
        if paused and over() then -- the amber time alone says it too
            tail = count .. "  " .. PAUSE .. time .. "|r"
            name = fit(KEEP_NAME)
        end
        if over() then -- the big number's unit goes before the rest of the name: "14.8k/hr"
            right:SetText((rate:gsub(" %a+/hr", "/hr")))
            name = fit(1)
        end
        if over() then -- the count and the time are what the line is for
            right:SetText("")
            name = fit(1)
        end
        if run.kind == "manual" then
            local full = left:GetText()
            left:SetText(name)
            self.nameButton:ClearAllPoints()
            self.nameButton:SetPoint("LEFT", left, "LEFT", 0, 0)
            self.nameButton:SetSize(math.min(max, left:GetStringWidth() or 0) + 3, ROW)
            left:SetText(full)
        end
        left:SetWidth(math.max(20, max))
    else
        left:SetWidth(0)
        left:SetText(rate)
        right:SetText("")
    end
    y = y - ROW
    self.frame:SetHeight(PAD - 2 - y + look.bottom)
end

-- Play, left of the clock while no run is active.
function LW:PlacePlayButton(on)
    local play = self.playButton
    play:SetShown(on)
    play:ClearAllPoints()
    play:SetPoint("RIGHT", self.lines.time, "LEFT", -3, 0)
end

-- Pause (or resume) and stop of `run`, at the right end of the badge, or of the compact view's line at
-- `y`; and the button over a manual run's name, which renames it. Nothing without a run.
function LW:PlaceRunButtons(run, y)
    local pause, stop = self.pauseButton, self.stopButton
    pause:SetShown(run ~= nil)
    stop:SetShown(run ~= nil)
    self.nameButton:SetShown(run ~= nil and run.kind == "manual")
    if not run then return end
    stop:ClearAllPoints()
    if y then
        stop:SetPoint("TOPRIGHT", -SIDE - GRIP_ROOM, y + 1)
    else
        stop:SetPoint("RIGHT", self.badge, "RIGHT", -1, 0)
    end
    pause:ClearAllPoints()
    pause:SetPoint("RIGHT", stop, "LEFT", 0, 0)
    ns.RunButtons.SetPaused(pause, run.paused == true)
end

function LW:Layout(hasRun, pieces, isPair)
    if settings().compact then return self:LayoutCompact(hasRun) end
    local L = self.lines
    L.compactLeft:Hide(); L.compactRight:Hide()
    local look = self:ApplyArt()
    local y = -look.top
    self:PlaceHeader(look, y)
    self:PlacePlayButton(not hasRun)
    y = y - ROW - look.gap
    self.badge:SetShown(hasRun)
    self:PlaceRunButtons(hasRun and ns.Session.CanPause(self.run) and self.run or nil)
    if hasRun then
        span(self.badge, y - 1, 2)
        y = y - 19
    end
    local open = hasRun and not settings().bossesFolded and self.bosses or nil
    y = ns.BossList:Draw(self.frame, open, y, SIDE, WIDTH - 2 * PAD)
    L.hero:Show(); L.heroUnit:Show()
    place(L.hero, y - 2 - (HERO_SIZE - self.heroSize) / 2) -- a smaller number stays centered
    placeRight(L.ttlLabel, y)
    placeRight(L.ttl, y - 11)
    L.ttlLabel:SetShown(not isPair)
    L.ttl:SetShown(not isPair)
    L.hero2:SetShown(isPair)
    L.hero2Unit:SetShown(isPair)
    if isPair then
        -- The unit hangs on the number's right, so leave room for it at the edge.
        L.hero2:ClearAllPoints()
        L.hero2:SetPoint("TOPRIGHT", -SIDE - 4 - (L.hero2Unit:GetStringWidth() or 0), y - 2)
    end
    y = y - 26
    for _, bar in ipairs(self.bars) do bar:Hide() end
    for _, row in pairs(self.rows) do
        for _, region in ipairs(row) do region:Hide() end
    end
    -- Framed bars get room above and below for the art.
    local barArt = Theme:ArtSpec("bars.art")
    local barPad = barArt and number(barArt.pad, 0) or 0
    self.visibleRows = {}
    for _, name in ipairs(pieces) do
        local bar = name == "bar1" and self.bar or name == "bar2" and self.bar2
        if bar then
            y = y - barPad
            span(bar, y)
            bar:Show()
            y = y - 16 - barPad
        else
            local row = self.rows[name]
            place(row.left, y); placeRight(row.right, y)
            for _, region in ipairs(row) do region:Show() end
            self.visibleRows[#self.visibleRows + 1] = row
            y = y - ROW
        end
    end
    self.divider:Show()
    span(self.divider, y - 2)
    Theme:Skin(self.frame, "divider", "frame.dividerArt", self.dividerPlain, self.divider)
    y = y - 6 - look.below
    L.kills:Show(); L.loot:Show(); L.notable:Show()
    L.deaths:SetShown((L.deaths:GetText() or "") ~= "")
    place(L.kills, y)
    self:PlaceNotable(y)
    y = y - ROW
    self.frame:SetHeight(PAD - 2 - y + look.bottom)
end

function LW:Refresh()
    if not self.frame then return end
    local s = ns.Session and ns.Session:Current()
    if not s then return end
    self:UpdateCompactButton() -- its size leaves less or more of the header for the clock
    local pieces, isPair = self:SetTexts(s)
    local run = ns.Session:ActiveRun()
    self.run = run
    self.bosses = run and ns.Bosses:List(run) or nil -- nil: no list to show
    if run then self:SetBadge(run, self.bosses) end
    self:Layout(run ~= nil, pieces, isPair)
    if self.nameBox and self.nameBox:IsShown() then self:PlaceNameBox() end
    ns.LiveTooltip:Refresh()
    self:UpdateHover() -- also catches a mouse that left while a menu or another frame covered the window
end

function LW:SetCompact(on)
    settings().compact = on and true or false
    self:Refresh()
    ns:Fire("SETTING_CHANGED", "compact")
end

function LW:SetLocked(on)
    settings().locked = on and true or false
    self:UpdateGrip()
    ns:Fire("SETTING_CHANGED", "locked")
end

function LW:SetHero(key)
    settings().hero = key
    self:Refresh()
    ns:Fire("SETTING_CHANGED", "hero")
end

-- Puts a file or an atlas on a texture and shows it; nil clears it and hides it. Refresh comes
-- here every second, so it keeps what it set last.
local function setTexture(t, file, atlas)
    local key = file and ((atlas and "atlas:" or "file:") .. file) or nil
    if key ~= t.key then
        if not file then
            t:SetTexture(nil)
        elseif atlas then
            t:SetAtlas(file)
        else
            t:SetTexture(file)
            t:SetTexCoord(0, 1, 0, 1)
        end
        t.key = key
    end
    t:SetShown(file ~= nil)
end

-- The minimize button: a minus while the window is full, a plus while it is compact.
function LW:UpdateCompactButton()
    local b = self.compactButton
    if not b then return end
    local compact = settings().compact == true
    -- A theme may draw the button in textures (controls.compactArt) instead of the plain ones.
    local art = Theme:Get("controls.compactArt")
    if type(art) ~= "table" or type(art.collapse) ~= "string" or type(art.expand) ~= "string" then art = nil end
    local atlas = art ~= nil and art.atlas ~= nil and art.atlas ~= false
    if atlas then
        if b.checkedArt ~= art or b.checkedAt ~= Theme.revision then -- Refresh comes here every second
            b.checkedArt, b.checkedAt = art, Theme.revision
            b.atlasKnown = Theme:AtlasInfo(art.collapse) ~= nil and Theme:AtlasInfo(art.expand) ~= nil
        end
        if not b.atlasKnown then art, atlas = nil, false end
    end
    local size = math.max(MINIMIZE_SIZE, art and number(art.size, MINIMIZE_SIZE) or MINIMIZE_SIZE)
    if size ~= b.size then
        b:SetSize(size, size)
        b.size = size
    end
    local highlight = art ~= nil and type(art.highlight) == "string" and art.highlight or nil
    b.bar:SetShown(not art)
    b.stem:SetShown(not art and compact)
    b.shine:SetShown(highlight == nil) -- art without its own highlight gets the plain one
    setTexture(b.art, art and (compact and art.expand or art.collapse), atlas)
    setTexture(b.artHighlight, highlight, atlas)
end

---------------------------------------------------------------------------
-- Tooltip (UI/LiveTooltip.lua) and menu
---------------------------------------------------------------------------
function LW:ShowTooltip(owner)
    if self.nameBox and self.nameBox:IsShown() then return end -- it would cover the box
    ns.LiveTooltip:Show(owner)
end

-- { text, func } per entry. An entry with `choices` is a submenu of { text, checked(), func }; a
-- choice with `choices` of its own is a submenu inside that one, and a `disabled` one is greyed.
function LW:MenuItems()
    local items = {}
    local choices = {}
    local s = self:Shown()
    -- Read once, so a choice can't turn selected while it is greyed in an open menu.
    local usable = {}
    for _, c in ipairs(LW.HERO_CHOICES) do usable[c.key] = LW:PinUsable(c.key, s) end
    -- The choice the window is following: a pin it can't show counts as Automatic.
    local function selected()
        local pin = settings().hero
        return usable[pin] and pin or "auto"
    end
    for i, c in ipairs(LW.HERO_CHOICES) do
        choices[i] = { text = c.text, disabled = not usable[c.key],
            checked = function() return selected() == c.key end,
            func = function() LW:SetHero(c.key) end }
    end
    -- The other runs have their own buttons on the window.
    local run = ns.Session:ActiveRun()
    if run and not ns.Session.CanPause(run) then
        items[#items + 1] = { text = "Stop run", func = function() ns.slash.run("stop") end }
    end
    items[#items + 1] = { text = "New session", func = function() ns.slash.new() end }
    items[#items + 1] = { text = "Big number", choices = choices }
    items[#items + 1] = { text = settings().compact and "Restore" or "Minimize",
        func = function() LW:SetCompact(not settings().compact) end }
    items[#items + 1] = { text = settings().locked and "Unlock position" or "Lock position",
        func = function() LW:SetLocked(not settings().locked) end }
    items[#items + 1] = { text = "Reset size", func = function() LW:SetScale(1) end }
    local themes, groups, byGroup = {}, {}, {}
    for _, t in ipairs(Theme:List()) do
        local into = themes
        if t.group then
            if not byGroup[t.group] then
                byGroup[t.group] = { text = t.group, choices = {} }
                groups[#groups + 1] = byGroup[t.group]
            end
            into = byGroup[t.group].choices
        end
        into[#into + 1] = { text = t.name, checked = function() return Theme:ActiveKey() == t.key end,
            func = function() Theme:SetTheme(t.key) end }
    end
    for _, group in ipairs(groups) do themes[#themes + 1] = group end
    items[#items + 1] = { text = "Theme", choices = themes }
    items[#items + 1] = { text = "Settings", func = function() ns.Options:Open() end }
    items[#items + 1] = { text = "Hide", func = function() LW:Toggle() end }
    return items
end

function LW:OpenMenu(owner)
    ns.LiveTooltip:Hide()
    local items = self:MenuItems()
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            local menuFont = ns.Widgets.MenuFont
            menuFont(root:CreateTitle("Taco Sesh"))
            for _, item in ipairs(items) do
                local entry = root:CreateButton(item.text, item.func)
                menuFont(entry)
                for _, c in ipairs(item.choices or {}) do
                    if c.choices then
                        local sub = entry:CreateButton(c.text)
                        menuFont(sub)
                        for _, d in ipairs(c.choices) do menuFont(sub:CreateRadio(d.text, d.checked, d.func)) end
                    else
                        local radio = entry:CreateRadio(c.text, c.checked, c.func)
                        if c.disabled then radio:SetEnabled(false) end
                        menuFont(radio)
                    end
                end
            end
        end)
    elseif EasyMenu then
        if not self.menuFrame then
            self.menuFrame = CreateFrame("Frame", "TacoSeshLiveMenu", UIParent, "UIDropDownMenuTemplate")
        end
        local menu = { { text = "Taco Sesh", isTitle = true, notCheckable = true } }
        for _, item in ipairs(items) do
            if not item.choices then
                menu[#menu + 1] = { text = item.text, func = item.func, notCheckable = true }
            end
            for _, c in ipairs(item.choices or {}) do
                local row = { text = item.text .. ": " .. c.text }
                if c.choices then
                    row.hasArrow, row.notCheckable, row.menuList = true, true, {}
                    for i, d in ipairs(c.choices) do row.menuList[i] = { text = d.text, func = d.func, checked = d.checked() } end
                else
                    row.func, row.checked = c.func, c.checked()
                    if c.disabled then row.disabled = 1 end
                end
                menu[#menu + 1] = row
            end
        end
        EasyMenu(menu, self.menuFrame, "cursor", 0, 0, "MENU")
    else
        ns.Print("/taco run <name>, /taco run stop, /taco live")
    end
end

---------------------------------------------------------------------------
-- Rename box for a manual run: a small window under the live window (above it near the screen's
-- bottom), drawn like it. `box.run` is the run being named.
---------------------------------------------------------------------------
local NAME_LETTERS = 32 -- about what the run badge has room for
local FIELD, BUTTON, GAP = 20, 22, 6
local RECENTS, RECENT = 3, 18

local function typedName(box)
    return (tostring(box.edit:GetText() or ""):match("^%s*(.-)%s*$"))
end

-- An edit box takes the theme's font by hand: it isn't a font string.
local function setEditFont(edit)
    local object = _G[Theme:FontName("live")]
    if not (object and object.GetFont) then return end
    edit:SetFontObject(object)
    local file, size, flags = object:GetFont()
    file = Theme:FontFile("live") or file
    if file then edit:SetFont(file, size or 10, flags or "") end
    edit:SetJustifyH("LEFT") -- a font object brings its own alignment
end

-- Save is greyed until there is a name.
local function setStart(box)
    local ready = typedName(box) ~= ""
    box.start:SetEnabled(ready)
    local art = ns.Widgets.Face(box.start, ready and "controls.artButton" or "controls.artButtonOff")
    box.start:SetAlpha((ready or art) and 1 or Theme:Get("controls.disabledAlpha"))
end

-- Renames the box's run, unless it has ended meanwhile.
local function saveName(name)
    local box = LW.nameBox
    if name == "" or not box:IsShown() then return end
    local run = box.run
    LW:CloseNameBox()
    if run and run == ns.Session:ActiveRun() then ns.Session:RenameRun(run, name) end
end

local function saveTyped()
    saveName(typedName(LW.nameBox))
end

-- The last manual run names of this character other than `current`, newest first, each once.
local function recentNames(current)
    local sessions = { ns.Session:Current() }
    for _, s in ipairs(ns.char.sessions) do sessions[#sessions + 1] = s end
    local names, seen = {}, { [current] = true }
    for _, s in ipairs(sessions) do
        local runs = type(s) == "table" and type(s.runs) == "table" and s.runs or {}
        for i = #runs, 1, -1 do
            local run = runs[i]
            if type(run) == "table" and run.kind == "manual" and type(run.name) == "string" and not seen[run.name] then
                seen[run.name] = true
                names[#names + 1] = run.name
                if #names == RECENTS then return names end
            end
        end
    end
    return names
end

-- The frame, title and text field of a small box drawn like the live window. Also the report and
-- export boxes. With a `height` the field holds many lines and scrolls; `box.field` is what to place.
function LW.NewBox(name, parent, title, height)
    local box = CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:Hide()
    box:SetFrameStrata("DIALOG")
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    Theme:Backdrop(box, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.liveArt")
    local band = Theme:Gradient(box:CreateTexture(nil, "BACKGROUND", nil, 1), "frame.topBand")
    Theme:Skin(box, "window", "frame.liveArt", { band })

    box.header = Theme:FontString(box, "OVERLAY", "live")
    Theme:TextColor(box.header, "text.liveHeader")
    box.header:SetText(title)
    local _, size = box.header:GetFont()
    box.headerBase = size or 10

    local field = height and CreateFrame("ScrollFrame", nil, box)
    local edit = CreateFrame("EditBox", nil, field or box)
    setEditFont(edit) -- the client refuses text in an edit box that has no font
    edit:SetHeight(FIELD)
    edit:SetAutoFocus(false)
    edit:SetTextInsets(5, 5, height and 4 or 0, height and 4 or 0)
    if field then
        edit:SetMultiLine(true)
        edit:SetMaxLetters(0) -- no limit
        edit:SetMaxBytes(0)
        field:SetScrollChild(edit)
        field:EnableMouse(true) -- below a short text
        field:SetScript("OnMouseUp", function() edit:SetFocus() end)
        field:EnableMouseWheel(true)
        field:SetScript("OnMouseWheel", function(self, delta)
            local at = (self:GetVerticalScroll() or 0) - delta * 40
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange() or 0, at)))
        end)
    end
    ns.Widgets.Box(field or edit, "card.fill", "card.border")
    box.edit, box.field, box.fieldHeight = edit, field or edit, height or FIELD

    box:SetScript("OnHide", function() edit:ClearFocus() end)
    if UISpecialFrames then table.insert(UISpecialFrames, name) end -- Escape without focus
    return box
end

-- Places the title and the field by the theme's art, as ApplyArt does the window. Returns the
-- side inset, the y under the field and the art. `between(side, y)` places what goes between the two
-- and returns the y under it.
function LW.LayoutBoxTop(box, between)
    local art = Theme:ArtSpec("frame.liveArt")
    local title = art and type(art.title) == "table" and art.title or {}
    local side = art and number(art.side, PAD) or PAD
    local y = -(art and number(art.top, PAD) or PAD)

    local size = number(title.size, box.headerBase)
    Theme:FontSize(box.header, size > 0 and size or box.headerBase)
    placeHeader(box, box, { title = Theme.POINTS[title.point] and title or nil }, y)
    -- A title the art places by itself needs no row of its own.
    y = y - (Theme.POINTS[title.point] and 0 or ROW) - (art and number(art.gap, 0) or 0) - 2

    if between then y = between(side, y) end
    box.field:ClearAllPoints()
    box.field:SetPoint("TOPLEFT", side, y)
    box.field:SetPoint("TOPRIGHT", -side, y)
    box.field:SetHeight(box.fieldHeight)
    setEditFont(box.edit)
    return side, y - box.fieldHeight, art
end

function LW:CreateNameBox()
    local box = LW.NewBox("TacoSeshRunName", self.frame, "Name this run")
    local edit = box.edit
    edit:SetMaxLetters(NAME_LETTERS)
    edit:SetScript("OnTextChanged", function() setStart(box) end)
    edit:SetScript("OnEnterPressed", saveTyped)
    edit:SetScript("OnEscapePressed", function() LW:CloseNameBox() end)

    box.start = ns.Widgets.Button(box, 80, BUTTON, "Save", "controls.shareFill", "controls.shareBorder")
    box.cancel = ns.Widgets.Button(box, 80, BUTTON, "Cancel", "controls.dropdownFill", "controls.dropdownBorder")
    box.start:SetScript("OnClick", saveTyped)
    box.cancel:SetScript("OnClick", function() LW:CloseNameBox() end)

    box.recentLabel = Theme:FontString(box, "OVERLAY", "liveMuted")
    Theme:TextColor(box.recentLabel, "text.liveMuted")
    box.recentLabel:SetText("Recent")
    box.recent = {}
    for i = 1, RECENTS do
        local b = ns.Widgets.Button(box, 80, RECENT, "", "card.fill", "card.border")
        b:SetScript("OnClick", function(self) saveName(self.name) end)
        box.recent[i] = b
    end

    self.nameBox = box
    return box
end

-- Sizes the box by the theme's art and puts it where there is room.
function LW:LayoutNameBox()
    local box = self.nameBox
    local width = self.width
    local side, y, art = LW.LayoutBoxTop(box)
    local rise = art and number(art.rise, 0) or 0
    y = y - GAP

    local each = (width - 2 * side - GAP) / 2
    for i, b in ipairs({ box.start, box.cancel }) do
        b:SetSize(each, BUTTON)
        b.label:SetWidth(each - 4)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", side + (i - 1) * (each + GAP), y)
    end
    ns.Widgets.Face(box.cancel, "controls.artButton")
    setStart(box)
    y = y - BUTTON

    local names = box.names or {}
    box.recentLabel:SetShown(#names > 0)
    if #names > 0 then
        y = y - GAP
        box.recentLabel:ClearAllPoints()
        box.recentLabel:SetPoint("TOPLEFT", side, y)
        y = y - ROW
    end
    for i, b in ipairs(box.recent) do
        local name = names[i]
        b.name = name
        b:SetShown(name ~= nil)
        if name then
            b:SetSize(width - 2 * side, RECENT)
            b.label:SetWidth(width - 2 * side - 8)
            b.label:SetText(name)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", side, y)
            y = y - RECENT - 2
        end
    end

    box:SetSize(width, -y + PAD + (art and number(art.bottom, 0) or 0))
    box.height, box.rise = -y + PAD + (art and number(art.bottom, 0) or 0), rise
    self:PlaceNameBox()
end

-- Under the window, or above it when the screen has no room below.
function LW:PlaceNameBox()
    local box = self.nameBox
    local height, rise = box.height, box.rise
    local bottom = self.frame:GetBottom()
    box:ClearAllPoints()
    if bottom and bottom < height + rise + 4 then
        box:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", 0, rise + 4)
    else
        box:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 0, -(rise + 4))
    end
end

-- Opens the box on the active manual run, its name selected, or goes back to the one that is open
-- with what was typed.
function LW:OpenNameBox()
    local run = ns.Session:ActiveRun()
    if not run or run.kind ~= "manual" then return end
    local box = self.nameBox or self:CreateNameBox()
    if box:IsShown() and box.run == run then return box.edit:SetFocus() end
    box.run = run
    -- A name from the command can be longer than the box takes: it isn't cut.
    local _, letters = run.name:gsub("[^\128-\191]", "")
    box.edit:SetMaxLetters(math.max(NAME_LETTERS, letters))
    box.edit:SetText(run.name)
    box.names = recentNames(run.name)
    self:LayoutNameBox()
    box:Show()
    ns.LiveTooltip:Hide()
    box.edit:SetFocus()
    box.edit:SetCursorPosition(0) -- a long name shows from its start
    box.edit:HighlightText()
end

function LW:CloseNameBox()
    local box = self.nameBox
    if not box then return end
    box.edit:ClearFocus()
    box:Hide()
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
-- Holds the window by its top left corner, so it grows and shrinks at the bottom and the badge
-- stays under the cursor when the boss list folds.
local function holdTop(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    if not left or not top then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

local function savePosition(frame)
    local point, _, relPoint, x, y = frame:GetPoint()
    settings().point = { point or "CENTER", relPoint or "CENTER", x or 0, y or 0 }
end

LW.MIN_SCALE, LW.MAX_SCALE = 0.6, 1.5

local function clampScale(s)
    return math.min(LW.MAX_SCALE, math.max(LW.MIN_SCALE, tonumber(s) or 1))
end

-- Scales the window and keeps its top left corner where it is on screen. Positions are in the
-- frame's own scaled units, so the offsets are converted.
function LW:SetScale(s)
    local new = clampScale(s)
    settings().scale = new
    local f = self.frame
    if not f then return ns:Fire("SETTING_CHANGED", "scale") end
    local left, top, old = f:GetLeft(), f:GetTop(), f:GetScale()
    f:SetScale(new)
    if left and top then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / new, top * old / new)
        savePosition(f)
    end
    ns:Fire("SETTING_CHANGED", "scale")
end

-- Dragging the grip scales the window by how far the cursor moved sideways.
function LW:StartGrip()
    local f = self.frame
    ns.LiveTooltip:Hide()
    self.gripStartX = (GetCursorPosition()) / UIParent:GetEffectiveScale()
    self.gripStartScale = f:GetScale()
    f:SetScript("OnUpdate", function() LW:DragGrip() end)
end

function LW:DragGrip()
    if not self.gripStartX then return end
    -- The release can be missed (the window was hidden mid-drag): stop once the button is up.
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return self:StopGrip() end
    local dx = (GetCursorPosition()) / UIParent:GetEffectiveScale() - self.gripStartX
    local base = self.width * self.gripStartScale
    self:SetScale(self.gripStartScale * (base + dx) / base)
end

function LW:StopGrip()
    local start, scale = self.gripStartX, self.gripStartScale
    self.gripStartX, self.gripStartScale = nil, nil
    self.frame:SetScript("OnUpdate", nil)
    if start then
        -- One last step to where the cursor is now.
        local dx = (GetCursorPosition()) / UIParent:GetEffectiveScale() - start
        self:SetScale(scale * (self.width * scale + dx) / (self.width * scale))
    end
    self:UpdateGrip()
end

-- Shown while the mouse is over an unlocked window, and during a drag even if the cursor is outside.
function LW:UpdateGrip()
    if self.grip then
        self.grip:SetShown(self.gripStartX ~= nil or (self.frame:IsMouseOver() and not settings().locked))
    end
end

-- Hovering shows the tooltip and the size grip. The window's children that
-- take the mouse call these themselves: in game GetScript returns a frame's own handler only.
function LW:HoverEnter()
    self:ShowTooltip(self.frame)
    self:UpdateHover()
end

function LW:HoverLeave()
    ns.LiveTooltip:Hide()
    self:UpdateHover()
end

function LW:UpdateHover()
    self:UpdateGrip()
end

-- A run button moves what is under the cursor: play turns into the run's line, and stop takes that
-- line away. The second of a double click must not act on what came there.
function LW:JustClickedRun()
    return self.runClick ~= nil and GetTime() - self.runClick < DOUBLE_CLICK
end

-- Where the cursor was when each child was pressed (see PassMouse and WasDragged).
local pressedAt = setmetatable({}, { __mode = "k" })

-- A child of the window that takes the mouse hands on hovering and, with `drag`, dragging.
function LW:PassMouse(child, drag)
    child:SetScript("OnEnter", function() LW:HoverEnter() end)
    child:SetScript("OnLeave", function() LW:HoverLeave() end)
    if not drag then return end
    child:RegisterForDrag("LeftButton")
    child:SetScript("OnDragStart", function() LW.frame:GetScript("OnDragStart")(LW.frame) end)
    child:SetScript("OnDragStop", function() LW.frame:GetScript("OnDragStop")(LW.frame) end)
    child:SetScript("OnMouseDown", function(self) pressedAt[self] = { GetCursorPosition() } end)
end

-- Whether the press on `child` (see PassMouse) moved the window rather than clicked.
function LW.WasDragged(child)
    local x, y = GetCursorPosition()
    local at = pressedAt[child]
    pressedAt[child] = nil
    return at ~= nil and (math.abs(x - at[1]) + math.abs(y - at[2])) > 5
end

local function showMinimizeTip(b)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    local r, g, bl = Theme:Color("text.tipLine")
    GameTooltip:AddLine(settings().compact and "Restore" or "Minimize", r, g, bl, true)
    GameTooltip:Show()
end

local function hideMinimizeTip(b)
    if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

function LW:Create()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "TacoSeshLive", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(WIDTH, 100)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    self.width, self.rise = WIDTH, 0
    Theme:Backdrop(f, "frame.liveBackdrop", "frame.liveBackground", "frame.liveBorder", "frame.liveArt")
    -- A fade along the top, over the backdrop's background, for the themes that have one.
    self.topBand = Theme:Gradient(f:CreateTexture(nil, "BACKGROUND", nil, 1), "frame.topBand")
    -- A theme with art draws it over the plain drawing, which steps aside.
    self.windowPlain = { self.topBand }
    Theme:Skin(f, "window", "frame.liveArt", self.windowPlain)
    f:SetScale(clampScale(settings().scale))
    local p = settings().point
    f:ClearAllPoints()
    if type(p) == "table" and p[1] then
        f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
        if not tostring(p[1]):find("^TOP") then holdTop(f) end -- saved before 0.5.0
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    self.frame = f

    local lines = {}
    -- `font` is a key of the theme's text.fonts, `color` a theme path.
    local function text(parent, font, color)
        local fs = Theme:FontString(parent, "OVERLAY", font or "live")
        if color then Theme:TextColor(fs, color) end
        return fs
    end
    lines.header = text(f, nil, "text.liveHeader")
    local _, headerSize = lines.header:GetFont()
    self.headerBase = headerSize or 10 -- what the art's title size gives way to
    self.headerSize = self.headerBase
    lines.time = text(f)
    lines.time:SetJustifyH("RIGHT")

    -- The compact view's second line: run (or rate) on the left, the small grey rate on the right.
    lines.compactLeft = text(f)
    lines.compactLeft:SetJustifyH("LEFT")
    lines.compactLeft:SetWordWrap(false)
    lines.compactRight = text(f, "liveMuted")
    lines.compactRight:SetJustifyH("RIGHT")
    lines.compactRight:SetWordWrap(false)
    lines.compactLeft:Hide(); lines.compactRight:Hide()

    -- Run badge: a tinted strip that shows only during a run.
    local badge = CreateFrame("Frame", nil, f)
    badge:SetHeight(16)
    local tint = badge:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints()
    Theme:Texture(tint, "card.runBadge")
    lines.run = text(badge, nil, "text.runName")
    lines.run:SetPoint("LEFT", 3, 0)
    lines.run:SetJustifyH("LEFT")
    lines.run:SetWordWrap(false)
    lines.runTime = text(badge, nil, "text.runName")
    lines.runTime:SetPoint("RIGHT", -3, 0)
    lines.runCount = text(badge)
    lines.runCount:SetPoint("RIGHT", lines.runTime, "LEFT", -8, 0)
    self.foldOpen = ns.Widgets.Triangle(badge, "down", 4, "controls.badgeArrow")
    self.foldOpen:SetPoint("LEFT", 3, 0)
    self.foldClosed = ns.Widgets.Triangle(badge, "right", 4, "controls.badgeArrow")
    self.foldClosed:SetPoint("LEFT", 5, 0)
    badge:Hide()
    self.badge = badge

    -- Hero number with its unit beside it, and a small two-line figure on the right.
    -- In a battleground that pays reputation a second number takes that figure's place.
    local function bigNumber(name)
        local fs, unit = text(f, "hero", "text.hero"), text(f, "liveMuted")
        Theme:FontSize(fs, HERO_SIZE, "text.heroFlags")
        unit:SetPoint("BOTTOMLEFT", fs, "BOTTOMRIGHT", 4, 2)
        lines[name], lines[name .. "Unit"] = fs, unit
    end
    bigNumber("hero")
    self.heroSize = HERO_SIZE
    bigNumber("hero2")
    lines.ttlLabel = text(f, "liveMuted")
    lines.ttlLabel:SetJustifyH("RIGHT")
    lines.ttl = text(f)
    lines.ttl:SetJustifyH("RIGHT")

    -- Progress bars with a dark background and a thin gold edge.
    local function progressBar()
        local bar = CreateFrame("StatusBar", nil, f)
        bar:SetHeight(11)
        Theme:BarTexture(bar, "bars.texture")
        local xp = Theme:RGB("bars.xp")
        bar:SetStatusBarColor(xp[1], xp[2], xp[3]) -- Refresh sets each bar's own
        -- The edge belongs to the bar, under its background, so it hides with it.
        local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
        edge:SetPoint("TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", 1, -1)
        Theme:Texture(edge, "bars.edge")
        local bg = bar:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        Theme:Texture(bg, "bars.background")
        -- Art around the bar for the themes that have it; the plain edge and background step aside.
        bar.plain = { edge, bg }
        Theme:Skin(bar, "bar", "bars.art", bar.plain)
        bar.text = text(bar)
        bar.text:SetPoint("CENTER", 0, 0)
        bar.text:SetWordWrap(false)
        return bar
    end
    self.bar, self.bar2 = progressBar(), progressBar()
    self.bars = { self.bar, self.bar2 }
    lines.barText, lines.barText2 = self.bar.text, self.bar2.text

    -- One row per stat. Layout shows the ones in use; regions in the array part hide with the row.
    local function row(left, right)
        lines[left], lines[right] = text(f), text(f)
        lines[right]:SetJustifyH("RIGHT")
        return { left = lines[left], right = lines[right], lines[left], lines[right] }
    end
    self.rows = {
        gained = row("gained", "gainedInfo"), -- directly under the bar
        pairHonor = row("pairHonor", "pairCap"), -- under each bar of a pair
        pairRep = row("pairRep", "pairNext"),
        honor = row("honor", "honorRate"),
        rep = row("repName", "repRate"),
        gold = row("gold", "net"),
        split = row("coin", "items"), -- in its place while a farm value is large
    }
    lines.repName:SetJustifyH("LEFT")
    lines.repName:SetWordWrap(false)
    lines.repNet = text(f)
    lines.repNet:SetPoint("LEFT", lines.repName, "RIGHT", 4, 0)
    table.insert(self.rows.rep, lines.repNet)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    Theme:Texture(divider, "frame.liveDivider")
    self.divider = divider
    self.dividerPlain = { divider }

    lines.kills = text(f)
    lines.loot = text(f)
    lines.loot:SetPoint("LEFT", lines.kills, "RIGHT", 12, 0)
    lines.deaths = text(f)
    lines.deaths:SetPoint("LEFT", lines.kills, "RIGHT", 8, 0)
    lines.notable = text(f)
    lines.notable:SetJustifyH("RIGHT") -- for the match record at the right end
    self.lines = lines

    f:SetScript("OnDragStart", function(self)
        ns.LiveTooltip:Hide()
        if not settings().locked then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        holdTop(self)
        savePosition(self)
        if LW.nameBox and LW.nameBox:IsShown() then LW:PlaceNameBox() end
    end)
    local button = CreateFrame("Button", nil, f)
    button:SetFrameLevel((f:GetFrameLevel() or 0) + 3)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.shine = ns.Widgets.Highlight(button, "controls.highlight")
    -- A minus, and with the stem a plus.
    button.bar = ns.Widgets.Solid(button, "OVERLAY", "controls.compactArrow")
    button.bar:SetPoint("CENTER", 0, 0)
    button.bar:SetSize(8, 2)
    button.stem = ns.Widgets.Solid(button, "OVERLAY", "controls.compactArrow")
    button.stem:SetPoint("CENTER", 0, 0)
    button.stem:SetSize(2, 8)
    button.art = button:CreateTexture(nil, "ARTWORK")
    button.art:SetAllPoints()
    button.artHighlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.artHighlight:SetAllPoints()
    button.artHighlight:SetBlendMode("ADD")
    button:SetScript("OnClick", function(self, which)
        if LW.WasDragged(self) then return end
        hideMinimizeTip(self)
        if which == "RightButton" then return LW:OpenMenu(LW.frame) end
        LW:SetCompact(not settings().compact)
        -- Still under the mouse: say what it does now.
        if self:IsVisible() and self:IsMouseOver() then showMinimizeTip(self) end
    end)
    LW:PassMouse(button, true)
    -- Its own tooltip instead of the window's.
    button:SetScript("OnEnter", function(self)
        ns.LiveTooltip:Hide()
        LW:UpdateHover()
        showMinimizeTip(self)
    end)
    button:SetScript("OnLeave", function(self)
        hideMinimizeTip(self)
        LW:UpdateHover()
    end)
    button:SetScript("OnHide", hideMinimizeTip)
    self.compactButton = button
    self:UpdateCompactButton()

    ns.RunButtons.Create(self)

    f:SetScript("OnMouseDown", function(self)
        self.downX, self.downY = GetCursorPosition()
    end)
    f:SetScript("OnMouseUp", function(self, button)
        local x, y = GetCursorPosition()
        local moved = self.downX and (math.abs(x - self.downX) + math.abs(y - self.downY)) > 5
        self.downX, self.downY = nil, nil
        if moved then return end
        if button == "RightButton" then
            LW:OpenMenu(self)
        elseif LW:JustClickedRun() then
            return
        elseif LW.bosses and LW.badge:IsShown() and LW.badge:IsMouseOver() then
            -- The badge takes no mouse of its own, so dragging and hovering work on it too.
            settings().bossesFolded = not settings().bossesFolded
            LW:Refresh()
        elseif ns.History then
            ns.History:Toggle()
        end
    end)
    f:SetScript("OnEnter", function() LW:HoverEnter() end)
    f:SetScript("OnLeave", function() LW:HoverLeave() end)
    f:SetScript("OnHide", function()
        ns.LiveTooltip:Hide()
        LW:CloseNameBox()
        LW:StopGrip() -- a hidden window gets no mouse up
    end)

    -- Size grip in the bottom right corner, shown while the mouse is over an unlocked window.
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(12, 12)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    Theme:ButtonTextures(grip, "chrome.gripNormal", "chrome.gripPushed", "chrome.gripHighlight")
    grip:Hide()
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not settings().locked then LW:StartGrip() end
    end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then LW:OpenMenu(f) else LW:StopGrip() end
    end)
    LW:PassMouse(grip)
    self.grip = grip

    return f
end

-- How to get a hidden window back: the command, and the minimap button while it is on screen.
local function sayHidden()
    local button = ns.MinimapButton and ns.MinimapButton.button
    local way = button and button:IsVisible() and ", or right-click the minimap button" or ""
    ns.Print("Live window hidden. Type /taco live to bring it back" .. way .. ".")
end

function LW:Toggle()
    local st = settings()
    st.shown = not st.shown
    self:Create()
    self.frame:SetShown(st.shown)
    if st.shown then self:Refresh() else sayHidden() end
    ns:Fire("SETTING_CHANGED", "liveShown")
end

function LW:SetShown(on)
    if (on and true or false) ~= (settings().shown and true or false) then self:Toggle() end
end

function LW:OnLogin()
    self:Create()
    self.frame:SetShown(settings().shown)
    self:Refresh()
    if self.ticker then self.ticker:Cancel() end
    self.ticker = C_Timer.NewTicker(1, function()
        if LW.frame and LW.frame:IsShown() then LW:Refresh() end
    end)
end

ns:On("BOSS_CHANGED", function()
    if LW.frame and LW.frame:IsShown() then LW:Refresh() end
end)

-- The rename box goes with its run; the window follows a run at once.
local function runChanged()
    local box = LW.nameBox
    if box and box:IsShown() and box.run ~= ns.Session:ActiveRun() then LW:CloseNameBox() end
    if LW.frame and LW.frame:IsShown() then LW:Refresh() end
end
ns:On("RUN_CHANGED", runChanged)
ns:On("SESSION_CHANGED", runChanged)

ns:On("SETTING_CHANGED", function(key)
    if key == "showAuctionValue" then LW:Refresh() end -- the auction pin follows it
end)

ns:On("THEME_CHANGED", function()
    loadTheme()
    LW:UpdateCompactButton()
    if LW.frame and LW.frame:IsShown() then LW:Refresh() end
    if LW.nameBox and LW.nameBox:IsShown() then LW:LayoutNameBox() end
end)
