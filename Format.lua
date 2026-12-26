-- Taco Sesh Tracker: text formatting helpers.
local _, ns = ...
local Format = {}
ns.Format = Format

local floor = math.floor

function Format.Duration(sec)
    sec = floor(math.max(0, tonumber(sec) or 0))
    if sec < 60 then return sec .. "s" end
    local m = floor(sec / 60)
    if m < 60 then return m .. "m" end
    return floor(m / 60) .. "h " .. (m % 60) .. "m"
end

-- A record's played time, with the time away when there was any to speak of: "1h 12m, 12min AFK".
-- A record without `away` is from before it was recorded, and says nothing about it.
function Format.Played(record)
    local away = Format.Away(record)
    return Format.Duration(record.played) .. (away and ", " .. away or "")
end

-- "6min AFK", from an hour up "1h 5min AFK"; nil under a minute and when it isn't known.
function Format.Away(record)
    local away = tonumber(record.away) or 0
    if away < 60 then return nil end
    local m = floor(away / 60)
    local hours = m >= 60 and floor(m / 60) .. "h " or ""
    return hours .. (m % 60) .. "min AFK"
end

-- The two largest non-zero units of a copper amount, each number followed by its unit label.
local function moneyText(copper, labels)
    copper = floor((tonumber(copper) or 0) + 0.5)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local units = { floor(copper / 10000), floor(copper / 100) % 100, copper % 100 }
    local first
    for i = 1, 3 do
        if units[i] > 0 then first = i; break end
    end
    if not first then return "0" .. labels[3] end
    local text = units[first] .. labels[first]
    if first < 3 and units[first + 1] > 0 then text = text .. " " .. units[first + 1] .. labels[first + 1] end
    return sign .. text
end

local LETTERS = { "g", "s", "c" }
local COINS = {
    "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
    "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
    "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}

function Format.Money(copper)
    return moneyText(copper, LETTERS)
end

-- Like Format.Money, with the game's coin icons instead of g/s/c. `signed` adds "+" to gains.
-- Icons match the text's height unless `size` gives them one in pixels.
function Format.CoinMoney(copper, signed, size)
    local text = moneyText(copper, COINS)
    if size then text = text:gsub(":0:0:2:0|t", ":" .. size .. ":" .. size .. ":2:0|t") end
    if signed and (tonumber(copper) or 0) >= 0 then text = "+" .. text end
    return text
end

function Format.SignedMoney(copper)
    copper = tonumber(copper) or 0
    if copper < 0 then return Format.Money(copper) end
    return "+" .. Format.Money(copper)
end

function Format.Number(n)
    n = floor((tonumber(n) or 0) + 0.5)
    local sign = n < 0 and "-" or ""
    local s = tostring(math.abs(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return sign .. out
end

-- A change with its sign: "+1,125" or "-25".
function Format.Signed(n)
    n = tonumber(n) or 0
    return (n >= 0 and "+" or "") .. Format.Number(n)
end

local function short(n, div, suffix)
    local s = string.format("%.1f", n / div):gsub("%.0$", "")
    return s .. suffix
end

function Format.Short(n)
    n = tonumber(n) or 0
    local a = math.abs(n)
    if a >= 1000000 then return short(n, 1000000, "m") end
    if a >= 1000 then return short(n, 1000, "k") end
    return tostring(floor(n + 0.5))
end

Format.NONE = "—"

-- Time until `left` more is earned at `rate` an hour; "—" without a gain.
function Format.TimeLeft(left, rate)
    if not rate or rate <= 0 then return Format.NONE end
    return Format.Duration(math.max(0, left) / rate * 3600)
end

-- "1,200 / 3,000 (40%)", or without the percentage.
function Format.Progress(value, size, withPercent)
    local text = Format.Number(value) .. " / " .. Format.Number(size)
    if withPercent == false then return text end
    return text .. " (" .. (size > 0 and floor(value / size * 100) or 0) .. "%)"
end

function Format.Rate(value, fmt)
    if value == nil then return Format.NONE end
    return fmt(floor(value + 0.5))
end

local RUN_ICONS = { dungeon = "INV_Misc_Key_10", raid = "INV_Misc_Head_Dragon_01" }

-- The banner of the player's own side.
function Format.PvPIcon()
    return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "INV_BannerPVP_01" or "INV_BannerPVP_02"
end

-- Inline icon for a run's kind, or "" when it has none.
function Format.RunIcon(kind)
    local icon = kind == "battleground" and Format.PvPIcon() or RUN_ICONS[kind]
    return icon and ("|TInterface\\Icons\\" .. icon .. ":12:12|t ") or ""
end

-- "3 won, 1 lost" from Stats.Matches, without the results there are none of. `word` is the color code of
-- the words; nil leaves them as they are. "" without any.
local RESULTS = { { "win", "won", "semantic.positive" }, { "loss", "lost", "semantic.negative" }, { "draw", "draw" } }
function Format.Matches(m, separator, word)
    local list = {}
    for _, r in ipairs(RESULTS) do
        local n = m[r[1]]
        if n > 0 then
            list[#list + 1] = (r[3] and (ns.Theme:Code(r[3]) .. n .. "|r") or n)
                .. (word and (word .. " " .. r[2] .. "|r") or (" " .. r[2]))
        end
    end
    return table.concat(list, separator)
end

-- How a battleground run's match went: "Won", "Lost", "Draw", "Left early" or "no result". "" while it
-- isn't over, for part of a match that counts elsewhere, and for any other run.
function Format.Result(run, muted)
    if run.kind ~= "battleground" then return "" end
    if run.result == "win" then return ns.Theme:Code("semantic.positive") .. "Won|r" end
    if run.result == "loss" then return ns.Theme:Code("semantic.negative") .. "Lost|r" end
    if run.result == "draw" then return muted .. "Draw|r" end
    if run.result == "left" then return muted .. "Left early|r" end
    return run.result == nil and run.stop and (muted .. "no result|r") or ""
end

-- "1 death", "5 deaths"; nil when there are none or it isn't known.
function Format.Deaths(n)
    if not n or n <= 0 then return nil end
    return Format.Number(n) .. (n == 1 and " death" or " deaths")
end

Format.CHAT_LIMIT = 255 -- bytes in one chat message

-- The first `limit` bytes of `text`, or a little less: never part of a letter.
local function cut(text, limit)
    if #text <= limit then return text end
    local at = math.max(0, limit)
    while at > 0 and text:byte(at + 1) >= 128 and text:byte(at + 1) < 192 do at = at - 1 end
    return text:sub(1, at)
end

-- One-line chat summary of a session or run record. `label` names it, `day` says when it was.
function Format.Summary(record, label, day)
    local Stats = ns.Stats
    local active = Stats.Active(record)
    local parts = { (Format.Duration(record.played):gsub(" ", "")) }
    local xp = Stats.TotalXP(record.stats)
    if xp > 0 then
        local rate = Stats.PerHour(xp, active)
        local text = Format.Number(xp) .. " XP"
        if rate then text = text .. " (" .. Format.Short(math.floor(rate + 0.5)) .. "/hr)" end
        parts[#parts + 1] = text
    end
    parts[#parts + 1] = (Format.SignedMoney(Stats.NetGold(record.stats)):gsub(" ", "")) .. " net"
    local kills = record.stats.kills or 0
    parts[#parts + 1] = Format.Number(kills) .. (kills == 1 and " kill" or " kills")
    local base = #parts

    local function perHour(amount)
        local rate = Stats.PerHour(amount, active)
        return rate and (Format.Short(math.floor(rate + 0.5)) .. "/hr") or nil
    end
    local st = record.stats
    if Stats.HasHonor(st) then
        local notes = {}
        if st.honor > 0 then notes[1] = perHour(st.honor) end
        if st.honorKills > 0 then notes[#notes + 1] = Format.Number(st.honorKills) .. " HK" end
        if st.killingBlows > 0 then notes[#notes + 1] = Format.Number(st.killingBlows) .. " KB" end
        parts[#parts + 1] = Format.Number(st.honor) .. " honor"
            .. (#notes > 0 and (" (" .. table.concat(notes, ", ") .. ")") or "")
    end
    local top = Stats.TopRep(st)
    if top then
        local rate = perHour(top.net)
        parts[#parts + 1] = Format.Signed(top.net) .. " " .. top.name .. (rate and (" (" .. rate .. ")") or "")
    end

    local function message()
        local about = label and day and (label .. ", " .. day) or label or day
        local head = about and ("Taco Sesh — " .. about .. ": ") or "Taco Sesh: "
        return head .. table.concat(parts, ", ")
    end
    local text = message()
    while #text > Format.CHAT_LIMIT and #parts > base do
        parts[#parts] = nil -- reputation goes first, then honor
        text = message()
    end
    -- A very long name is cut before any number.
    if #text > Format.CHAT_LIMIT and label then
        label = cut(label, #label - (#text - Format.CHAT_LIMIT) - 3) .. "..."
        text = message()
    end
    return cut(text, Format.CHAT_LIMIT)
end
