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

---------------------------------------------------------------------------
-- /ggrolls [gap]: four made-up rolls at once, each on a stand-in roll frame, stacked like the game's
-- (gap = pixels between the frames, default 4). Each gets its own bar on top of its frame (under the
-- frame above until hovered when the gap is small; /ggrolls 30 leaves room). Click Need / Greed /
-- Pass on a frame (or wait: it picks for you at 10-18 s): the frame goes and its bar joins the
-- column. The sample party picks over time and rolls as they pick (so the lead moves); a roll ends
-- once everyone has picked: a winner, or on the last one everyone passes (unless you roll on it).
-- /ggrolls stop clears it. Nothing is rolled: the game's roll frames are never touched.
---------------------------------------------------------------------------
local DEV = "|cffff66ccGearGuide dev|r "
local BASE_Y, FRAME_W, FRAME_H = 220, 280, 58
local ROLLS = {  -- item, name if the DB has none, quality color; your pick if you don't; the others' picks
    { 14146, "Gloves of Spell Mastery", "a335ee", auto = { 13, "greed" },
      picks = { { 1.5, "Shana", "need" }, { 3, "Bort", "greed" }, { 4.5, "Elwyn", "pass" }, { 6, "Mirra", "pass" } } },
    { 13340, "Cape of the Black Baron", "0070dd", auto = { 10, "need" },
      picks = { { 2, "Bort", "greed" }, { 3.5, "Shana", "pass" }, { 5, "Elwyn", "need" }, { 7, "Mirra", "greed" } } },
    { 12940, "Dal'Rend's Sacred Charge", "0070dd", auto = { 16, "pass" },
      picks = { { 2.5, "Elwyn", "pass" }, { 4, "Shana", "greed" }, { 5.5, "Bort", "need" }, { 8, "Mirra", "pass" } } },
    { 13965, "Blackhand's Breadth", "0070dd", auto = { 18, "pass" },  -- everyone passes
      picks = { { 3, "Mirra", "pass" }, { 4.5, "Bort", "pass" }, { 6.5, "Shana", "pass" }, { 8.5, "Elwyn", "pass" } } },
}
local frames = {}  -- stand-in roll frames, one per ROLLS entry (made once, reused)
local run          -- the running test: { token, ids, gap }
local token = 0

local function me() return (UnitName("player") or "?"):lower() end
local function cap(s) return (s:gsub("^%l", string.upper)) end

-- The shown frames bottom-up, like the game's container: they close up when one goes.
local function stack()
    local y = BASE_Y
    for _, f in ipairs(frames) do
        if f:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, y)
            y = y + FRAME_H + (run and run.gap or 4)
        end
    end
    if ns.Party.LayoutRolls then ns.Party.LayoutRolls() end  -- (the column's spot when no frame is left)
end

local function choose(r, key, kind)
    if r.choices[key] then return false end
    r.choices[key] = kind
    r.order[#r.order + 1] = key
    if kind ~= "pass" then r.rolled[key] = math.random(1, 100) end
    return true
end

-- Everyone picked: a second later the roll is over (the best Need, else Greed, wins; or all passed).
local function maybeEnd(i)
    local P, t = ns.Party, run
    local id = t and t.ids[i]
    local r = id and P.rolls[id]
    if not r or r.ending then return end
    if not r.choices[me()] then return end
    for _, m in ipairs(r.a.members or {}) do if not r.choices[m.name:lower()] then return end end
    r.ending = true
    C_Timer.After(1, function()
        if run ~= t or P.rolls[id] ~= r then return end
        local key, kind, roll = P.Leader(r)
        if key then
            r.winner, r.winnerRoll = key, roll
            r.winnerName = key ~= me() and cap(key) or nil
            print(DEV .. "roll " .. i .. " over: " .. (key == me() and "you" or cap(key)) .. " won (" .. kind .. " " .. roll
                .. "); the bar shows it 8 s (longer while hovered)")
        else
            r.allPassed = true
            print(DEV .. "roll " .. i .. " over: everyone passed")
        end
        P.EndRoll(id)
    end)
end

local function pickMine(i, kind, auto)
    local P, t = ns.Party, run
    local r = t and P.rolls[t.ids[i]]
    if not r or not choose(r, me(), kind) then return end
    if auto then print(DEV .. "roll " .. i .. ": picked " .. cap(kind) .. " for you") end
    frames[i]:Hide()  -- like the game: your roll frame goes, the bar stays (joins the column)
    stack()
    P.ShowRoll(t.ids[i])
    maybeEnd(i)
end

local function makeFrame(i)
    local Skin = ns.Skin
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    Skin:SetBackdrop(f, "panel", "border")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(38, 38)
    f.icon:SetPoint("LEFT", f, "LEFT", 10, 0)
    f.name = Skin:Text(f, Skin.SIZE.normal, "text")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -2)
    f.name:SetPoint("RIGHT", f, "RIGHT", -96, 0)
    f.name:SetWordWrap(false)
    local hint = Skin:Text(f, Skin.SIZE.small, "textDim")
    hint:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 2)
    hint:SetText("Dev roll " .. i .. ": nothing is rolled")
    local x = -10
    for _, kind in ipairs({ "pass", "greed", "need" }) do  -- right to left, like the game's
        local b = CreateFrame("Button", nil, f)
        b:SetSize(26, 26)
        b:SetPoint("RIGHT", f, "RIGHT", x, 0)
        local tex = b:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        ns.Party.SetChoiceIcon(tex, kind)
        b:SetScript("OnClick", function() pickMine(i, kind) end)
        x = x - 28
    end
    f:Hide()
    return f
end

local function stopRolls(quiet)
    local P = ns.Party
    local t = run
    run = nil
    token = token + 1
    if t then
        for _, id in ipairs(t.ids) do P.rolls[id] = nil end
    end
    for _, f in ipairs(frames) do f:Hide() end
    if t then
        for _, id in ipairs(t.ids) do P.ShowRoll(id) end  -- no roll: the bar goes
    end
    if t and not quiet then print(DEV .. "roll test stopped") end
end

local function rollTest(arg)
    local P = ns.Party
    if not (P and P.rolls and P.ShowRoll and P.EndRoll and P.SetStandInFrame and P.SampleAssessment and P.Leader) then
        print(DEV .. "no Party API") return
    end
    arg = (arg or ""):match("^%s*(.-)%s*$")
    stopRolls(true)
    if arg == "stop" then print(DEV .. "roll test stopped") return end
    local t = { ids = {}, gap = tonumber(arg) or 4 }
    run = t
    local function after(delay, fn) C_Timer.After(delay, function() if run == t then fn() end end) end
    for i, def in ipairs(ROLLS) do
        local id = "devroll" .. i
        t.ids[i] = id
        frames[i] = frames[i] or makeFrame(i)
        local item = ns:GetItem(def[1])
        local name = item and item.n or def[2]
        local start = (i - 1) * 0.6
        after(start, function()
            local f = frames[i]
            local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(def[1])) or (GetItemIcon and GetItemIcon(def[1]))
            f.icon:SetTexture(icon or 134400)
            f.name:SetText("|cff" .. def[3] .. name .. "|r")
            P.rolls[id] = { item = "item:" .. def[1], name = name, a = P.SampleAssessment(), choices = {}, order = {},
                rolled = {}, at = GetTime(), preview = true,
                link = "|cff" .. def[3] .. "|Hitem:" .. def[1] .. "::::::::|h[" .. name .. "]|h|r" }
            P.SetStandInFrame(id, f)
            f:Show()
            stack()
            P.ShowRoll(id)
        end)
        for _, pk in ipairs(def.picks) do
            after(start + pk[1], function()
                local r = P.rolls[id]
                if r and choose(r, pk[2]:lower(), pk[3]) then P.ShowRoll(id); maybeEnd(i) end
            end)
        end
        after(def.auto[1], function() pickMine(i, def.auto[2], true) end)
    end
    print(DEV .. "roll test: 4 rolls on stand-in roll frames, " .. t.gap .. " px apart. Click Need/Greed/Pass "
        .. "(or wait: picked for you at 10-18 s). Hover a bar to open it. /ggrolls stop ends it.")
end

SLASH_GEARGUIDEROLLS1 = "/ggrolls"
SlashCmdList.GEARGUIDEROLLS = rollTest
