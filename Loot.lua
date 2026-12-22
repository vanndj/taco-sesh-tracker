-- Taco Sesh Tracker: counts the player's loot from loot chat messages.
-- Fires LOOT(link, quantity, quality), and LOOT_VALUE(copper, sets) with the vendor price of what was
-- looted and the counter sets it belongs to (see Session:Sets), and AUCTION_VALUE(copper, sets) with
-- the same at auction price (see Auction.lua). Bought, mailed and quest items arrive as "You receive
-- item" and have no loot value.
local _, ns = ...
local L = ns:NewModule("Loot")

-- Turns a client format string ("You receive loot: %sx%d.") into an anchored Lua pattern.
function L.BuildPattern(fmt)
    local p = tostring(fmt):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    p = p:gsub("%%%%%d%%%$s", "(.+)"):gsub("%%%%%d%%%$d", "(%%d+)") -- positional %1$s / %2$d
    p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. p .. "$"
end

local COLOR_QUALITY = {
    ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5,
}

function L.Quality(link)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getInfo then
        local ok, _, _, q = pcall(getInfo, link) -- nothing until the client has loaded the item
        if ok and q then return q end
    end
    local named = tostring(link):match("|cnIQ(%d+):") -- the client's usual link color: |cnIQ2:
    if named then return tonumber(named) end
    local color = tostring(link):match("|c%x%x(%x%x%x%x%x%x)")
    return color and COLOR_QUALITY[color:lower()] or 1
end

local patterns -- { pattern, hasQuantity, looted }, multiples first

local function buildPatterns()
    patterns = {}
    local function add(fmt, multi, looted)
        if type(fmt) == "string" and fmt ~= "" then
            patterns[#patterns + 1] = { L.BuildPattern(fmt), multi, looted }
        end
    end
    add(LOOT_ITEM_SELF_MULTIPLE, true, true)
    add(LOOT_ITEM_PUSHED_SELF_MULTIPLE, true, false)
    add(LOOT_ITEM_SELF, false, true)
    add(LOOT_ITEM_PUSHED_SELF, false, false)
end

-- The item, how many, and whether it was looted rather than received some other way.
function L:Parse(text)
    if not patterns then buildPatterns() end
    for i = 1, #patterns do
        local link, qty = tostring(text):match(patterns[i][1])
        if link then
            return link, patterns[i][2] and (tonumber(qty) or 1) or 1, patterns[i][3]
        end
    end
end

-- The vendor price of one; nil until the client has loaded the item.
function L.Price(link)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not getInfo then return nil end
    local ok, price = pcall(function() return (select(11, getInfo(link))) end)
    return ok and ns.PlainNumber(price) or nil
end

local waiting = {} -- itemID -> { { link, quantity, sets }, ... } not loaded yet

-- Prices `qty` of a loaded item, once.
local function priced(link, qty, vendor, sets)
    if vendor > 0 then ns:Fire("LOOT_VALUE", vendor * qty, sets) end
    local auction = ns.Auction.Value(link, vendor)
    if auction > 0 then ns:Fire("AUCTION_VALUE", auction * qty, sets) end
end

local function value(link, qty)
    local price = L.Price(link)
    if price then
        priced(link, qty, price, ns.Session:Sets())
        return
    end
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if not id then return end
    waiting[id] = waiting[id] or {}
    table.insert(waiting[id], { link, qty, ns.Session:Sets() })
end

ns:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, id)
    local list = waiting[id]
    if not list then return end
    waiting[id] = nil
    for _, item in ipairs(list) do
        local price = L.Price(item[1])
        if price then priced(item[1], item[2], price, item[3]) end
    end
end)

ns:RegisterEvent("CHAT_MSG_LOOT", function(_, text)
    if not ns.ready or type(text) ~= "string" then return end
    local link, qty, looted = L:Parse(text)
    if link then
        ns:Fire("LOOT", link, qty, L.Quality(link))
        if looted then value(link, qty) end
    end
end)
