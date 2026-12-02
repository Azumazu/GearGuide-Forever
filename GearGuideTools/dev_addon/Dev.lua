-- GearGuide dev-only file. dev.py copies it into the game folder and lists it in the game's copy
-- of GearGuide.toc; it is never in GearGuide/, so releases (zip, CurseForge) can't contain it.
-- Counts the players who shared sources with us in the last hour and shows the number in a tiny
-- label under the mini tracker. The count is refreshed hourly (first time 10 minutes after login).
local _, ns = ...

local WINDOW, REFRESH, FIRST = 3600, 3600, 600  -- seconds
local seen = {}       -- [sender] = GetTime() of their last message
local shown           -- the count on the label; nil until the first refresh
local label

local function recount()
    local cutoff, n = GetTime() - WINDOW, 0
    for sender, at in pairs(seen) do
        if at < cutoff then seen[sender] = nil else n = n + 1 end
    end
    shown = n
end

local function updateLabel()
    local mini = _G.GearGuideMiniFrame
    if not mini then return end
    if not label then
        label = mini:CreateFontString(nil, "OVERLAY")
        label:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        label:SetPoint("TOPRIGHT", mini, "BOTTOMRIGHT", -2, -1)
    end
    label:SetText(shown and ("|cffff66ccdev|r " .. shown .. " sharing") or "|cffff66ccdev|r counting...")
end

-- Comm.lua calls this for every sharing message it receives (only when this file is loaded).
function ns:DevShared(sender)
    seen[sender] = GetTime()
end

hooksecurefunc(ns, "RefreshMini", updateLabel)  -- the mini frame is created on first show
C_Timer.After(FIRST, function()
    recount(); updateLabel()
    C_Timer.NewTicker(REFRESH, function() recount(); updateLabel() end)
end)
