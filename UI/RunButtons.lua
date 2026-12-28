-- Taco Sesh Tracker: the live window's buttons for runs. Play starts one, pause (or resume) and
-- stop go with the one that runs, except in a battleground, and clicking a manual run's name renames
-- it. The window places them.
local _, ns = ...
local B = {}
ns.RunButtons = B

local W, Theme = ns.Widgets, ns.Theme

local SIZE = 14 -- the click area; the shapes are about 8

local TIPS = {
    play = "Start a run",
    pause = "Pause: what you earn now counts for the session, not the run",
    resume = "Resume",
    stop = "Stop and save the run",
    name = "Click to rename",
}

local function showTip(b)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    local r, g, bl = Theme:Color("text.tipLine")
    GameTooltip:AddLine(TIPS[b.tipKey], r, g, bl, true)
    GameTooltip:Show()
end

local function hideTip(b)
    if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

-- A button of the window: a right click opens the window's menu, and a drag moves the window.
local function make(LW, tipKey, onClick)
    local b = CreateFrame("Button", nil, LW.frame)
    b:SetSize(SIZE, SIZE)
    b:SetFrameLevel((LW.frame:GetFrameLevel() or 0) + 3) -- over the run badge
    b.tipKey = tipKey
    W.Highlight(b, "controls.highlight")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, which)
        if LW.WasDragged(self) then return end
        if which == "RightButton" then
            hideTip(self)
            return LW:OpenMenu(LW.frame)
        end
        hideTip(self)
        onClick()
        LW.runClick = GetTime()
        LW:Refresh()
        -- Still under the mouse: say what it does now. Not over the rename box it just opened.
        local renaming = LW.nameBox and LW.nameBox:IsShown()
        if not renaming and self:IsVisible() and self:IsMouseOver() then showTip(self) end
    end)
    LW:PassMouse(b, true)
    -- Its own tooltip instead of the window's.
    b:SetScript("OnEnter", function(self)
        ns.LiveTooltip:Hide()
        LW:UpdateHover()
        showTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        hideTip(self)
        LW:UpdateHover()
    end)
    b:SetScript("OnHide", hideTip)
    b:Hide()
    return b
end

local function center(region)
    region:SetPoint("CENTER", 0, 0)
    return region
end

local function triangle(b, color)
    return center(W.Triangle(b, "right", 5, color))
end

-- Zone names of the open world, or the game's name for where the player is.
local function zoneName()
    local place = ns.Zones.Place()
    local name = type(place) == "number" and type(ns.db.zoneNames) == "table" and ns.db.zoneNames[place]
    if type(name) == "string" and name ~= "" then return name end
    local text = GetRealZoneText and GetRealZoneText()
    if not ns.Secret(text) and type(text) == "string" and text ~= "" then return text end
    return "Manual run"
end

function B.SetPaused(b, paused)
    b.play:SetShown(paused)
    b.pause:SetShown(not paused)
    b.tipKey = paused and "resume" or "pause"
end

-- Makes LW.playButton, LW.pauseButton, LW.stopButton and LW.nameButton.
function B.Create(LW)
    local S = ns.Session
    LW.playButton = make(LW, "play", function()
        if not S:ActiveRun() then ns.StartRunHere(zoneName()) end
    end)
    triangle(LW.playButton, "controls.playIcon")

    local pause = make(LW, "pause", function()
        local run = S:ActiveRun()
        if not run then return end
        if run.paused then S:ResumeRun() else S:PauseRun() end
    end)
    pause.play = triangle(pause, "controls.playIcon")
    local bars = CreateFrame("Frame", nil, pause)
    bars:SetSize(6, 8)
    for _, x in ipairs({ 0, 4 }) do W.Place(W.Solid(bars, "OVERLAY", "controls.pauseIcon"), x, 0, 2, 8) end
    pause.pause = center(bars)
    B.SetPaused(pause, false)
    LW.pauseButton = pause

    local stop = make(LW, "stop", function()
        local run = S:ActiveRun()
        if S.CanPause(run) then ns.slash.run("stop") end
    end)
    stop.square = center(W.Solid(stop, "OVERLAY", "controls.stopIcon"))
    stop.square:SetSize(7, 7)
    LW.stopButton = stop

    LW.nameButton = make(LW, "name", function() LW:OpenNameBox() end)
end
