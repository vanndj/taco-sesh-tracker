-- Taco Sesh Tracker: works out where each gold and XP change came from.
-- Fires GOLD(source, amount), REPAIR(amount) for the part of spent gold that paid for repairs,
-- and XP(source, amount).
local _, ns = ...
local A = ns:NewModule("Attribution")

A.QUEST_WINDOW = 2
A.KILL_WINDOW = 2
A.LOOT_GRACE = 0.5
A.MAIL_GRACE = 1 -- gold taken from a letter can arrive just after the mailbox closed
A.REPAIR_WINDOW = 2 -- paying and the repair cost going down can come this far apart, either way round
A.SHARE_WINDOW = 1 -- "Your share of the loot" can arrive just before or just after the money

local ctx = { merchant = false, mail = false, mailClosedAt = nil, loot = false, lootClosedAt = nil, questAt = nil, killAt = nil,
    shareAt = nil, held = 0,
    repairCost = nil, spent = 0, spentAt = nil, cheaper = 0, cheaperAt = nil, guildAt = nil } -- see Repairs
A.ctx = ctx

local function within(stamp, window)
    return stamp ~= nil and (GetTime() - stamp) <= window
end

local function lootActive()
    return ctx.loot or within(ctx.lootClosedAt, A.LOOT_GRACE)
end

function A:IsMaxLevel()
    local xpMax = UnitXPMax("player")
    if xpMax == 0 then return true end
    local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel()
    return maxLevel ~= nil and (UnitLevel("player") or 0) >= maxLevel
end

local function maxLevel()
    return GetMaxPlayerLevel and GetMaxPlayerLevel() or nil
end

-- Record current money/XP/level as the baseline without counting anything.
function A:SetBaselines()
    local char = ns.char
    char.lastMoney = GetMoney() or 0
    char.lastXP = UnitXP("player") or 0
    char.lastXPMax = UnitXPMax("player") or 0
    char.lastLevel = UnitLevel("player") or 0
    self.pendingLevel = nil
end

function A:OnLogin()
    ctx.held = 0
    ctx.repairCost, ctx.spent, ctx.cheaper, ctx.guildAt = nil, 0, 0, nil
    self:SetBaselines()
end

---------------------------------------------------------------------------
-- Gold
---------------------------------------------------------------------------
function A:GoldSource()
    if ctx.merchant then return "vendor" end
    if ctx.mail then return "mail" end
    if within(ctx.questAt, A.QUEST_WINDOW) then return "quest" end
    if lootActive() or within(ctx.shareAt, A.SHARE_WINDOW) then return "loot" end
    if within(ctx.mailClosedAt, A.MAIL_GRACE) then return "mail" end
    return "other"
end

-- In a group, gold with no context may be a loot share whose chat message hasn't arrived
-- yet; hold it briefly before calling it "other".
local function flushHeld()
    if ctx.held > 0 then
        local amount = ctx.held
        ctx.held = 0
        ns:Fire("GOLD", "other", amount)
    end
end

function A:OnLootShare()
    ctx.shareAt = GetTime()
    if ctx.held > 0 then
        local amount = ctx.held
        ctx.held = 0
        ns:Fire("GOLD", "loot", amount)
    end
end

-- Repairs. Nothing announces one, but it lowers the player's money and the cost of repairing
-- everything by the same amount. Two things lower only the cost: a repair the guild bank pays, and
-- selling damaged gear.
local function repairCost()
    if not (ctx.merchant and CanMerchantRepair and GetRepairAllCost) then return nil end
    local can = CanMerchantRepair()
    if ns.Secret(can) or not can then return nil end
    return ns.PlainNumber((GetRepairAllCost()))
end

local function matchRepair()
    if not within(ctx.spentAt, A.REPAIR_WINDOW) then ctx.spent = 0 end
    if not within(ctx.cheaperAt, A.REPAIR_WINDOW) then ctx.cheaper = 0 end
    local paid = math.min(ctx.spent, ctx.cheaper)
    if paid <= 0 then return end
    ctx.spent, ctx.cheaper = ctx.spent - paid, ctx.cheaper - paid
    ns:Fire("REPAIR", paid)
end

function A:CheckRepair()
    local cost, last = repairCost(), ctx.repairCost
    if cost then
        ctx.repairCost = cost
        if last and cost < last and not within(ctx.guildAt, A.REPAIR_WINDOW) then
            if not within(ctx.cheaperAt, A.REPAIR_WINDOW) then ctx.cheaper = 0 end
            ctx.cheaper, ctx.cheaperAt = ctx.cheaper + last - cost, GetTime()
        end
    end
    matchRepair()
end

local function merchant(open)
    ctx.merchant = open
    ctx.repairCost = open and repairCost() or nil
end

function A:OnMoney()
    local char = ns.char
    local money = GetMoney()
    if not money then return end
    local last = char.lastMoney
    char.lastMoney = money
    if last == nil then return end
    local delta = money - last
    if delta < 0 then
        ns:Fire("GOLD", "spent", -delta)
        if not within(ctx.spentAt, A.REPAIR_WINDOW) then ctx.spent = 0 end
        ctx.spent, ctx.spentAt = ctx.spent - delta, GetTime()
        self:CheckRepair()
    elseif delta > 0 then
        if ctx.merchant then ctx.repairCost, ctx.cheaper = repairCost(), 0 end -- sold, not repaired
        local source = self:GoldSource()
        if source == "other" and IsInGroup and IsInGroup() and C_Timer then
            if ctx.held == 0 then C_Timer.After(A.SHARE_WINDOW, flushHeld) end
            ctx.held = ctx.held + delta
        else
            ns:Fire("GOLD", source, delta)
        end
    end
end

---------------------------------------------------------------------------
-- XP
---------------------------------------------------------------------------
function A:XPSource()
    if within(ctx.questAt, A.QUEST_WINDOW) then return "quest" end
    if within(ctx.killAt, A.KILL_WINDOW) then return "kill" end
    return "other"
end

function A:OnXP()
    local char = ns.char
    local xp = UnitXP("player") or 0
    local xpMax = UnitXPMax("player") or 0
    local level = math.max(UnitLevel("player") or 0, self.pendingLevel or 0)
    local lastXP, lastXPMax, lastLevel = char.lastXP, char.lastXPMax, char.lastLevel
    self.pendingLevel = nil

    local gain = 0
    if lastXP == nil or lastLevel == nil then
        gain = 0
    elseif maxLevel() and lastLevel >= maxLevel() then
        gain = 0 -- already at max level: XP isn't tracked
    elseif level == lastLevel then
        if xp < lastXP and lastXPMax and lastXPMax > 0 then
            -- XP wrapped but the client hasn't reported the new level yet.
            gain = (lastXPMax - lastXP) + xp
            level = lastLevel + 1
        elseif xpMax > 0 then
            gain = xp - lastXP
        end
    elseif level == lastLevel + 1 then
        gain = ((lastXPMax or 0) - lastXP) + xp
    elseif level > lastLevel + 1 then
        gain = xp -- the in-between level maximums aren't known
    end

    char.lastXP, char.lastXPMax = xp, xpMax
    char.lastLevel = math.max(level, lastLevel or 0)
    if gain > 0 then
        ns:Fire("XP", self:XPSource(), gain)
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function on(event, fn)
    ns:RegisterEvent(event, function(...)
        if ns.ready and ns.char then fn(...) end
    end)
end

on("MERCHANT_SHOW", function() merchant(true) end)
on("MERCHANT_CLOSED", function() merchant(false) end)
on("UPDATE_INVENTORY_DURABILITY", function() A:CheckRepair() end)
on("MAIL_SHOW", function() ctx.mail = true end)
-- MAIL_CLOSED never fires in this client; only this tells that the mailbox closed.
local MAILBOX = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo or 17
on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if kind == MAILBOX and ctx.mail then ctx.mail, ctx.mailClosedAt = false, GetTime() end
end)
-- In case a closing event was missed: no window survives a loading screen.
on("PLAYER_ENTERING_WORLD", function()
    merchant(false)
    ctx.mail = false
end)
on("LOOT_OPENED", function() ctx.loot = true; ctx.lootClosedAt = nil end)
on("LOOT_CLOSED", function() ctx.loot = false; ctx.lootClosedAt = GetTime() end)
on("QUEST_TURNED_IN", function() ctx.questAt = GetTime() end)
on("PLAYER_MONEY", function() A:OnMoney() end)
on("CHAT_MSG_MONEY", function() A:OnLootShare() end)
on("PLAYER_XP_UPDATE", function(_, unit)
    if unit == nil or unit == "player" then A:OnXP() end
end)
on("PLAYER_LEVEL_UP", function(_, level)
    -- The XP update that follows does the counting; remember the new level for it.
    level = tonumber(level)
    if level then A.pendingLevel = math.max(A.pendingLevel or 0, level) end
end)

if hooksecurefunc and RepairAllItems then
    hooksecurefunc("RepairAllItems", function(guildPays)
        if guildPays then ctx.guildAt = GetTime() end
    end)
end

ns:On("KILL", function() ctx.killAt = GetTime() end)
