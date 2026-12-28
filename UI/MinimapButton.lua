-- Taco Sesh Tracker: a draggable minimap button (no libraries required).
local _, ns = ...
local MB = ns:NewModule("MinimapButton")

local Stats, Format = ns.Stats, ns.Format
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function settings()
    return ns.db.settings.minimap
end

-- Title plus time, XP/hr, gold/hr and kills for the current session.
function MB:TooltipLines()
    local lines = { "Taco Sesh" }
    local s = ns.Session and ns.Session:Current()
    if not s then return lines end
    lines[#lines + 1] = "Time: " .. Format.Played(s)
    if not (ns.Attribution and ns.Attribution:IsMaxLevel()) then
        lines[#lines + 1] = "XP/hr: " .. Format.Rate(Stats.PerHour(Stats.TotalXP(s.stats), Stats.Active(s)), Format.Number)
    end
    local earned, net = Stats.Earned(s.stats), Stats.NetGold(s.stats)
    lines[#lines + 1] = "Gold/hr: " .. Format.Rate(Stats.PerHour(earned, Stats.Active(s)), Format.Money)
    if net ~= earned then lines[#lines + 1] = "Net gold: " .. Format.Money(net) end
    lines[#lines + 1] = "Kills: " .. Format.Number(s.stats.kills)
    local run = ns.Session:ActiveRun()
    if run then
        lines[#lines + 1] = "Run: " .. run.name .. " (" .. Format.Duration(run.played) .. (run.paused and ", paused" or "") .. ")"
    end
    return lines
end

function MB:ShowTooltip(owner)
    if not GameTooltip or not ns.ready then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    local lines = self:TooltipLines()
    GameTooltip:AddLine(lines[1])
    local r, g, b = ns.Theme:Color("text.tipText")
    for i = 2, #lines do GameTooltip:AddLine(lines[i], r, g, b) end
    GameTooltip:AddLine(" ")
    r, g, b = ns.Theme:Color("text.tipHint")
    GameTooltip:AddLine("Left-click: history", r, g, b)
    GameTooltip:AddLine("Right-click: live window", r, g, b)
    GameTooltip:AddLine("Drag: move this button", r, g, b)
    GameTooltip:Show()
end

function MB:OnClick(button)
    if button == "RightButton" then
        if ns.LiveWindow then ns.LiveWindow:Toggle() end
    elseif ns.History then
        ns.History:Toggle()
    end
end

function MB:UpdatePosition()
    if not self.button then return end
    local angle = math.rad(tonumber(settings().angle) or 220)
    local radius = (Minimap:GetWidth() / 2) + 10
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function MB:Create()
    if self.button or not Minimap then return self.button end

    local b = CreateFrame("Button", "TacoSeshMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    ns.Theme:ButtonTextures(b, nil, nil, "chrome.minimapHighlight")

    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    ns.Theme:Icon(background, "chrome.minimapBackground")
    background:SetPoint("TOPLEFT", 7, -5)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ns.ICON)
    icon:SetPoint("TOPLEFT", 7, -6)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    ns.Theme:Icon(border, "chrome.minimapBorder")
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, button) MB:OnClick(button) end)
    b:SetScript("OnEnter", function(self) MB:ShowTooltip(self) end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            settings().angle = math.deg(atan2(cy / scale - my, cx / scale - mx))
            MB:UpdatePosition()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

    self.button = b
    self:UpdatePosition()
    return b
end

function MB:Refresh()
    if settings().hide then
        if self.button then self.button:Hide() end
    else
        self:Create()
        if self.button then self.button:Show() end
    end
end

function MB:Toggle()
    local st = settings()
    st.hide = not st.hide
    self:Refresh()
    ns.Print("Minimap button " .. (st.hide and "hidden" or "shown") .. ".")
    ns:Fire("SETTING_CHANGED", "minimap")
end

function MB:SetShown(on)
    if (on and true or false) ~= (not settings().hide) then self:Toggle() end
end

function MB:OnLogin()
    self:Refresh()
end
