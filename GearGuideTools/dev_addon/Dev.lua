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

-- /ggqueue: three made-up rolls at once, to watch the roll window queue. Roll 1 shows; 2 and 3 wait
-- ("2 more rolls waiting") and keep filling in meanwhile. Each result shows 8 s from when it's on
-- screen, then the next one comes: about 28 s in all. No game roll frame, so the window sits at its
-- last spot (or the default one). Nothing is rolled.
local function queueTest()
    local P = ns.Party
    if not (P and P.rolls and P.ShowRoll and P.SampleAssessment) then print("GearGuide dev: no Party API") return end
    local me = (UnitName("player"))
    local items = { { 14146, "Gloves of Spell Mastery" }, { 13340, "Cape of the Black Baron" }, { 12940, "Dal'Rend's Sacred Charge" } }
    local ids = {}
    for i, it in ipairs(items) do
        local id = "queuetest" .. i
        ids[i] = id
        P.rolls[id] = { item = "item:" .. it[1], name = it[2], a = P.SampleAssessment(), choices = {}, order = {},
            rolled = {}, at = GetTime(), preview = true,
            link = "|cffa335ee|Hitem:" .. it[1] .. "::::::::|h[" .. it[2] .. "]|h|r" }
    end
    local function step(delay, fn) C_Timer.After(delay, fn) end
    local function pick(i, who, kind, roll)
        local r = P.rolls[ids[i]]
        if not r then return end
        local key = who:lower()
        r.choices[key] = kind; r.order[#r.order + 1] = key
        if roll then r.rolled[key] = roll end
        P.ShowRoll(ids[i])
    end
    local function win(i, who, roll)
        local r = P.rolls[ids[i]]
        if not r then return end
        r.winner, r.winnerName, r.winnerRoll = who:lower(), who, roll
        print("|cffff66ccGearGuide dev|r roll " .. i .. " over (" .. who .. " won)"
            .. (P.ActiveRoll() == ids[i] and ": on screen" or ": waits its turn"))
        P.EndRoll(ids[i])
    end
    for i = 1, 3 do step((i - 1) * 0.5, function() P.ShowRoll(ids[i]) end) end
    step(1.0, function() pick(1, "Shana", "need") end)
    step(1.5, function() pick(2, "Bort", "greed") end)
    step(2.0, function() pick(1, me, "greed") end)
    step(2.5, function() pick(3, "Elwyn", "pass") end)
    step(3.0, function() pick(2, me, "need", 71); win(2, me, 71) end)                         -- 2 ends first, queued
    step(4.0, function() P.rolls[ids[1]].rolled.shana = 87; P.rolls[ids[1]].rolled[me:lower()] = 40; win(1, "Shana", 87) end)
    step(6.0, function() local r = P.rolls[ids[3]]; if r then r.allPassed = true end
        print("|cffff66ccGearGuide dev|r roll 3 over (everyone passed): waits its turn"); P.EndRoll(ids[3]) end)
    for _, t in ipairs({ 5, 13, 21, 29 }) do
        step(t, function()
            print(string.format("|cffff66ccGearGuide dev|r %ds: on screen %s, waiting %d", t, tostring(P.ActiveRoll()), #P.rollQueue))
        end)
    end
    print("|cffff66ccGearGuide dev|r queue test: 3 rolls, about 28 s.")
end

SLASH_GEARGUIDEQUEUE1 = "/ggqueue"
SlashCmdList.GEARGUIDEQUEUE = queueTest
