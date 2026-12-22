-- Taco Sesh Tracker: what looted items would bring at auction, by Auctionator's last scanned
-- prices (its public API only). Optional: without Auctionator nothing here records anything.
local _, ns = ...
local A = {}
ns.Auction = A

local CALLER = "TacoSeshTracker"
local UNSELLABLE = { [1] = true, [4] = true, [7] = true, [8] = true } -- bind on pickup, quest, account bound
local QUEST_CLASS = 12

-- Auctionator's version 1 API, or nil when there is none to ask.
local function api()
    local root = type(Auctionator) == "table" and Auctionator.API
    local v1 = type(root) == "table" and root.v1
    if type(v1) ~= "table" then return nil end
    if type(v1.GetAuctionPriceByItemLink) ~= "function" and type(v1.GetAuctionPriceByItemID) ~= "function" then
        return nil
    end
    return v1
end

function A.Available()
    return api() ~= nil
end

-- A price function's answer in copper; nil for an error, no price or anything that isn't one.
local function ask(fn, key)
    if type(fn) ~= "function" or key == nil then return nil end
    local ok, price = pcall(fn, CALLER, key)
    price = ok and ns.PlainNumber(price) or nil
    if price and price >= 1 and price < math.huge then return math.floor(price) end
end

local function canBeAuctioned(link)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not getInfo then return true end
    local ok, class, bind = pcall(function()
        local info = { getInfo(link) }
        return info[12], info[14]
    end)
    if not ok then return true end
    return ns.PlainNumber(class) ~= QUEST_CLASS and not UNSELLABLE[ns.PlainNumber(bind) or 0]
end

-- The auction price of one, when it can be auctioned and has been seen there; otherwise `vendor`.
function A.Value(link, vendor)
    local v1 = api()
    if not (v1 and canBeAuctioned(link)) then return vendor end
    return ask(v1.GetAuctionPriceByItemLink, link)
        or ask(v1.GetAuctionPriceByItemID, tonumber(tostring(link):match("item:(%d+)")))
        or vendor
end
