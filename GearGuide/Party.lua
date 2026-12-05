local _, ns = ...

---------------------------------------------------------------------------
-- Party gear and loot rolls. GearGuide reads what nearby party members wear through the game's
-- normal Inspect (one member at a time, out of combat, in inspect range), so it works whether
-- they use GearGuide or not. When a group loot roll starts, a small panel on top of the roll frame
-- shows what the item is worth to you and to each party member it's an upgrade for, and the same
-- is printed (to you only) in chat.
-- Inspect window: an "Inspect in GearGuide" button loads that player's gear as a build.
---------------------------------------------------------------------------
local Party = {}
ns.Party = Party

local INSPECT_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local REFRESH_AFTER = 300  -- seconds before a member's gear is read again
local INSPECT_TIMEOUT = 4
local TICK = 3

local members = {}         -- guid -> { name, class, level, spec, links = { [slot] = link }, at }
local pending              -- { guid, unit, at, callback }

local function now() return (GetTime and GetTime()) or 0 end
-- Unit facts can be secret (client-protected) in instances: those read as unknown (nil), never
-- compared, tested or used as keys (that's a Lua error for the player).
local Plain = ns.Plain
local function guidOf(u) return UnitGUID and Plain(UnitGUID(u)) end
local function exists(u) return UnitExists and Plain(UnitExists(u)) and true or false end
local function isPlayer(u) return not UnitIsPlayer or Plain(UnitIsPlayer(u)) ~= false end
local function connected(u) return not UnitIsConnected or Plain(UnitIsConnected(u)) ~= false end
local function levelOf(u) local l = UnitLevel and Plain(UnitLevel(u)); return type(l) == "number" and l or nil end

-- Spec of an inspected player: the talent tree with the most points (classic-era clients take an
-- isInspect flag), else nil.
local function inspectedSpec(class)
    if type(GetTalentTabInfo) ~= "function" or type(GetNumTalentTabs) ~= "function" then return nil end
    local ok, numTabs = pcall(GetNumTalentTabs, true)
    if not ok or not numTabs or numTabs == 0 then return nil end
    local bestTab, best = nil, 0
    for tab = 1, numTabs do
        local okInfo, a, _, c, _, e = pcall(GetTalentTabInfo, tab, true)
        local points = okInfo and ((type(a) == "number") and tonumber(e) or tonumber(c)) or 0
        if (points or 0) > best then bestTab, best = tab, points end
    end
    if not bestTab then return nil end
    for _, s in ipairs(ns:GetSpecs(class)) do
        if s.tab == bestTab then return s.key end
    end
end

local function readUnit(unit)
    local guid = guidOf(unit)
    if not guid then return end
    local _, class = UnitClass(unit)
    class = Plain(class)
    local m = members[guid] or {}
    members[guid] = m
    -- Names can be secret inside instances (they can't be compared or edited then): keep the last plain one.
    m.name, m.class, m.level = ns.Plain(UnitName(unit)) or m.name, class or m.class, levelOf(unit) or m.level
    m.links = {}
    for _, slot in ipairs(INSPECT_SLOTS) do
        local link = Plain(GetInventoryItemLink(unit, slot))
        if type(link) == "string" then m.links[slot] = link end
    end
    m.spec = inspectedSpec(class) or m.spec
    m.at = now()
    return m
end

local function inspectWindowOpen()
    return InspectFrame ~= nil and InspectFrame.IsShown ~= nil and InspectFrame:IsShown()
end

-- Starts an inspect of `unit` (a party member or the target). callback(unit) runs when it's ready.
function Party.Inspect(unit, callback)
    if pending and now() - pending.at < INSPECT_TIMEOUT then return false end
    if not (exists(unit) and isPlayer(unit) and CanInspect and NotifyInspect and Plain(CanInspect(unit))) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local guid = guidOf(unit)
    if not guid then return false end
    pending = { guid = guid, unit = unit, at = now(), callback = callback }
    NotifyInspect(unit)
    return true
end

local function partyUnits()
    local out = {}
    if IsInRaid and IsInRaid() then return out end  -- raids use master loot: party only
    for i = 1, 4 do
        local u = "party" .. i
        if exists(u) and isPlayer(u) then out[#out + 1] = u end
    end
    return out
end

-- Every few seconds: inspect one party member whose gear is unknown or old, if they're in range.
local function tick()
    if not (UnitGUID and NotifyInspect and CanInspect) then return end  -- no Inspect in this client
    if pending and now() - pending.at < INSPECT_TIMEOUT then return end
    pending = nil
    if inspectWindowOpen() or (InCombatLockdown and InCombatLockdown()) then return end
    for _, u in ipairs(partyUnits()) do
        local m = members[guidOf(u) or ""]
        local stale = not m or not m.at or now() - m.at > REFRESH_AFTER
        local inRange = connected(u) and (not CheckInteractDistance or Plain(CheckInteractDistance(u, 1)))
        if stale and inRange and Party.Inspect(u) then return end
    end
end

-- The inspect ticker runs only in a party (raids use master loot, solo has no one to inspect).
local ticker
local function updateTicker()
    local party = IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid())
    if party and not ticker and C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(TICK, tick)
    elseif not party and ticker then
        ticker:Cancel(); ticker = nil
    end
end

---------------------------------------------------------------------------
-- What an item is worth to someone: score gain over what they wear in that slot (the weaker one
-- of two rings/trinkets), nil if they can't use it.
---------------------------------------------------------------------------
local function context(class, specKey, level)
    local spec = ns:GetSpecInfo(class, specKey)
    local key = spec and spec.key
    local weights = ns:GetWeights(class, key, level)
    return weights, { class = class, spec = key, role = spec and spec.role or "MELEE", level = level }
end

local function wornItem(link)
    if not link then return nil end
    local id = ns.LinkToId(link)
    return (ns.LinkBonus(link) and ns:ItemFromLink(link)) or (id and ns:GetItem(id)) or ns:ItemFromLink(link)
end

-- gain (number) or nil; links: { [slot] = link } of what they wear.
function Party.Gain(item, class, specKey, level, links)
    if not item or not item.eq then return nil end
    if (item.rl or 0) > (level or 1) or not ns:IsUsable(item, class, level) then return nil end
    if not ns.WeaponTypeAllowed(item, class, specKey, level) then return nil end
    local groups = ns:GroupsForItem(item, ns:WeaponSetup(class, specKey, level))
    if not groups then return nil end
    local weights, ctx = context(class, specKey, level)
    ctx.wornSets = ns.SetCounts and ns:SetCounts(links) or nil  -- set bonuses from what they wear
    local score = ns:Score(item, weights, ctx)
    if score <= 0 then return nil end
    local best
    for _, key in ipairs(groups) do
        local g = ns.SLOT_GROUP_BY_KEY[key]
        local base
        for _, slot in ipairs(g and g.inv or {}) do
            local worn = wornItem(links[slot])
            local s = worn and ns:Score(worn, weights, ctx) or 0
            if base == nil or s < base then base = s end
        end
        local gain = score - (base or 0)
        if best == nil or gain > best then best = gain end
    end
    return best
end

-- The item record for a link or id: a random variant's own stats, else the database entry, else
-- the client cache.
function Party.ItemFor(link)
    local id = ns.LinkToId(link)
    return (ns.LinkBonus(link) and ns:ItemFromLink(link)) or (id and ns:GetItem(id)) or ns:ItemFromLink(link)
end

local function myLinks()
    local links = {}
    for _, slot in ipairs(INSPECT_SLOTS) do links[slot] = GetInventoryItemLink("player", slot) end
    return links
end

-- What an item is worth to you over what you wear (nil: you can't use it, or it isn't gear).
function Party.MyGain(link, item)
    item = item or Party.ItemFor(link)
    if not item then return nil end
    return Party.Gain(item, ns:GetPlayerClass(), ns:GetPlayerSpec(), UnitLevel("player"), myLinks())
end

-- For a loot roll: { me = gain or nil, others = { {name, class, gain}, ... }, unchecked = n }
function Party.Assess(link)
    local item = Party.ItemFor(link)
    -- gear: equippable gear GearGuide knows (gains are only worked out for that).
    local gear = item and item.eq and ns.EQUIPLOC_GROUP[item.eq] and true or false
    local out = { others = {}, unchecked = 0, item = item, gear = gear }
    if gear then out.me = Party.MyGain(link, item) end
    local units = partyUnits()
    out.inParty = #units > 0
    out.members = {}  -- everyone in the party: { name, class, spec, gain (nil: no upgrade), checked }
    for _, u in ipairs(units) do
        local m = members[guidOf(u) or ""]
        local gain
        if not gear then
            -- not gear: just the names (and their picks)
        elseif m and m.links then
            gain = Party.Gain(item, m.class, m.spec, levelOf(u) or m.level, m.links)
            if gain and gain > 0.05 then
                out.others[#out.others + 1] = { name = m.name, class = m.class, spec = m.spec, gain = gain }
            else
                gain = nil
            end
        else
            out.unchecked = out.unchecked + 1
        end
        local _, class = UnitClass(u)
        class = ns.Plain(class)
        out.members[#out.members + 1] = { name = ns.Plain(UnitName(u)) or (m and m.name), class = class or (m and m.class),
            spec = m and m.spec, gain = gain, checked = m and m.links and true or false }
    end
    table.sort(out.others, function(a, b) return a.gain > b.gain end)
    table.sort(out.members, function(a, b)
        if (a.gain or -1) ~= (b.gain or -1) then return (a.gain or -1) > (b.gain or -1) end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

local function classLabel(class)
    local t = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
    return t or (class and (class:sub(1, 1) .. class:sub(2):lower())) or "?"
end

local function gainText(gain)
    return string.format("%+.1f", gain)
end

-- Lines for the roll tooltip and the chat summary.
function Party.Summary(a)
    local parts = {}
    if a.me and a.me > 0.05 then parts[#parts + 1] = "you (" .. gainText(a.me) .. ")" end
    for _, o in ipairs(a.others) do
        parts[#parts + 1] = string.format("%s (%s, %s)", o.name or "?", classLabel(o.class), gainText(o.gain))
    end
    return parts
end

---------------------------------------------------------------------------
-- Group loot rolls: a small window on the roll frame, the roll tooltip, and one chat line per roll.
---------------------------------------------------------------------------
local PREVIEW = "preview"  -- the preview's roll (Party.Preview): its own stand-in roll window
local previewFrame

local function rollFrame(rollID)
    if rollID == PREVIEW then return previewFrame end
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        local f = _G["GroupLootFrame" .. i]
        if f and f.rollID == rollID then return f end
    end
end

-- A small window on top of each roll frame, styled like the main window (theme, custom colors,
-- border style): what the item is worth to you and to each party member, and who picked Need,
-- Greed, Disenchant or Pass (the game's own roll icons). Kept in our own table: writing fields
-- onto Blizzard's frames can taint them. Parented to the roll frame, so it hides with it.
-- One window at a time: several rolls at once wait in a queue (rollQueue, in roll order) and each
-- gets its turn when the one before it is done, so nothing overlaps. The window sits on top of the
-- topmost roll frame on screen (nothing covers it); with no roll frame up (you picked) it stays
-- where it was until its roll is over, shows the winner for RESULT_SECONDS, then the next one
-- comes. A roll's result countdown starts when it's on screen, so a queued result isn't skipped.
-- Panels are parented to UIParent and reused.
local rollPanels = {}
Party.rollPanels = rollPanels  -- (tests)
local panelPool = {}
local hookedFrames = setmetatable({}, { __mode = "k" })
local RESULT_SECONDS = 8
local activeRoll       -- the roll whose window is on screen
local rollQueue = {}   -- rolls waiting for their turn, oldest first
Party.rollQueue = rollQueue  -- (tests)
function Party.ActiveRoll() return activeRoll end
local lastSpot         -- { left, bottom, width } of the last window, for a window with no roll frame to sit on
local showRollPanel
local WON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t "

-- [rollID] = { item = "item:...", a = assessment, choices = { [name] = "need"|"greed"|"disenchant"|"pass" },
--              order = { names in the order they chose }, at = GetTime() }
local rolls = {}
Party.rolls = rolls  -- (tests)

local PANEL_W, HEADER_H, ROW_H, PAD, ICON, MAX_ROWS = 200, 20, 16, 7, 14, 4  -- a party: you + 4
local FREE_W = 280  -- with no roll frame to take the width from

Party.CHOICE_ICONS = {
    need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    disenchant = "Interface\\Buttons\\UI-GroupLoot-DE-Up",
    pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
}

-- The roll window's own art for a pick where the client has it, else the classic button textures.
function Party.SetChoiceIcon(tex, kind)
    local atlas = "lootroll-toast-icon-" .. kind .. "-up"
    if tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        tex:SetAtlas(atlas)
    else
        tex:SetTexture(Party.CHOICE_ICONS[kind])
    end
end

-- A player's name as a key: from a player link ("|Hplayer:Bob-Realm|h[Bob]|h"), without color codes,
-- brackets or realm, lower case; so a name from chat, the loot history and the party all match.
-- A player's name for showing: from a player link ("|Hplayer:Bob-Realm|h[Bob]|h"), without other
-- links ("|HlootHistory:..|h[Loot]|h: "), color codes, brackets or realm.
local function cleanName(name)
    name = ns.Plain(name)
    if type(name) ~= "string" then return nil end
    name = name:match("|Hplayer:([^:|]+)") or name:gsub("|H.-|h.-|h", ""):gsub("^[%s:]+", "")
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s*%[", ""):gsub("%]%s*$", "")
    name = name:gsub("%-.*$", ""):match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end

-- The same name as a key, lower case. WoW: Forever names have a surname: the loot history and
-- chat say "Hitang Eruz", the party list (UnitName) just "Hitang". The first word is in both.
local function short(name)
    name = cleanName(name)
    return name and name:lower():match("^(%S+)") or nil
end

-- Forever sometimes writes an item as plain "[Name]" instead of a link (chat lines, the loot
-- history): a roll matches an item by ID when there is one, else by name.
local function bracketName(text)
    return type(text) == "string" and text:match("%[(.-)%]") or nil
end
local function rollHasItem(r, text)
    if type(text) ~= "string" or r.preview then return false end
    local id = ns.LinkToId(text)
    if id and ns.LinkToId(r.item) == id then return true end
    if text:find("|Hitem:", 1, true) then return false end  -- a real link to some other item
    local n = bracketName(text)
    return n ~= nil and r.name ~= nil and n == r.name
end

local ROLL_W = 24  -- the roll number's column

-- Rows from a y offset down (the winner view puts them under WINNER!).
local function placeRows(p, top)
    for i, row in ipairs(p.rows) do
        row.icon:ClearAllPoints()
        row.icon:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, top - (i - 1) * ROW_H)
    end
end

-- One row: { label, value, pick kind, roll } (nil: hidden).
local function fillRow(row, l)
    row.name:SetText(l and l[1] or "")
    row.value:SetText(l and l[2] or "")
    row.roll:SetText(l and l[4] and tostring(l[4]) or "")
    row.name:SetShown(l and true or false)
    row.value:SetShown(l and true or false)
    row.roll:SetShown(l and l[4] and true or false)
    local kind = l and l[3]
    if kind then Party.SetChoiceIcon(row.icon, kind) end
    row.icon:SetShown(kind and true or false)
end

local function newRollPanel()
    local Skin = ns.Skin
    local p = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    -- The main window's backdrop: theme and custom colors, border style, a light vignette.
    Skin:WindowBackdrop(p, { vignette = 18 })
    p:EnableMouse(false)  -- clicks pass through to whatever is under it

    -- Header like the main window's: darker band inside the border, logo, gold GEARGUIDE.
    local header = CreateFrame("Frame", nil, p)
    p.header = header
    Skin:PlaceHeader(p)
    header:SetHeight(HEADER_H)
    local bg = header:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local c = Skin.C.header
    bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\GearGuide\\Media\\icon")
    logo:SetSize(14, 14)
    logo:SetPoint("LEFT", header, "LEFT", PAD, 0)
    local mark = Skin:GradientWordmark(header, "GEARGUIDE", 10, 1)
    mark:SetPoint("LEFT", logo, "RIGHT", 6, 0)

    p.rows = {}
    for i = 1, MAX_ROWS + 1 do  -- +1: "you"
        local icon = p:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ICON, ICON)
        local name = Skin:Text(p, Skin.SIZE.small, "text")
        name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
        name:SetPoint("RIGHT", p, "RIGHT", -PAD - 60 - ROLL_W, 0)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        -- The number they rolled, in gold, between the name and what the item is worth to them.
        local roll = Skin:StrongText(p, Skin.SIZE.small, "accent")
        roll:SetPoint("RIGHT", p, "RIGHT", -PAD - 60, 0)
        roll:SetPoint("TOP", icon, "TOP", 0, 0)
        roll:SetJustifyH("RIGHT")
        local value = Skin:Text(p, Skin.SIZE.small, "text")
        value:SetPoint("RIGHT", p, "RIGHT", -PAD, 0)
        value:SetPoint("TOP", icon, "TOP", 0, 0)
        value:SetJustifyH("RIGHT")
        p.rows[i] = { icon = icon, name = name, roll = roll, value = value }
    end
    placeRows(p, -HEADER_H - 4)
    p.note = Skin:Text(p, Skin.SIZE.small, "textDim")
    p.note:SetJustifyH("LEFT")
    -- Winner view (the roll is over): a gold WINNER! with the name under it.
    p.winMark = Skin:GradientWordmark(p, "WINNER!", 16, 1.5)
    p.winMark:SetPoint("TOP", p, "TOP", 0, -HEADER_H - 10)
    p.youWonMark = Skin:GradientWordmark(p, "YOU WON!", 16, 1.5)  -- when it's you
    p.youWonMark:SetPoint("TOP", p, "TOP", 0, -HEADER_H - 10)
    p.winName = Skin:StrongText(p, 14, "text")
    p.winName:SetPoint("TOP", p.winMark, "BOTTOM", 0, -6)
    p.winName:SetJustifyH("CENTER")
    p.winItem = Skin:StrongText(p, 12, "text")  -- the item, under someone else's name
    p.winItem:SetPoint("TOP", p.winName, "BOTTOM", 0, -3)
    p.winItem:SetJustifyH("CENTER")
    p.winSub = Skin:Text(p, Skin.SIZE.small, "textDim")
    p.winSub:SetJustifyH("CENTER")
    return p
end

local KIND_LABEL = { need = "Need", greed = "Greed", disenchant = "Disenchant", pass = "Pass" }

-- The roll is over and someone won: the rows give way to WINNER! (or YOU WON!), the name (or the
-- item) and the winning pick and roll, nothing else. Returns the height.

local function showWinner(p, r)
    local me = short(UnitName("player"))
    p.note:Hide()
    local class = r.winnerClass
    if not class then
        if r.winner == me then class = ns:GetPlayerClass() end
        for _, m in ipairs(r.a.members or {}) do
            if short(m.name) == r.winner then class = m.class end
        end
    end
    local mine = r.winner == me
    if mine then
        -- YOU WON! with the item under it (its link shows in its quality color).
        p.winName:SetText(r.link or ("[" .. (r.name or "?") .. "]"))
    else
        local name = r.winnerName or r.winner
        p.winName:SetText((class and ns:ClassColorHex(class) or "|cffffffff") .. name .. "|r")
        p.winItem:SetText(r.link or ("[" .. (r.name or "?") .. "]"))
    end
    p.winItem:SetShown(not mine)  -- YOU WON!: the item is already the line under it
    p.winSub:ClearAllPoints()
    p.winSub:SetPoint("TOP", mine and p.winName or p.winItem, "BOTTOM", 0, -3)
    local sub = {}
    local kind = r.choices[r.winner]
    local roll = r.winnerRoll or r.rolled[r.winner]  -- the history's winner may come without it
    if kind and KIND_LABEL[kind] then sub[#sub + 1] = KIND_LABEL[kind] .. (roll and (" " .. roll) or "")
    elseif roll then sub[#sub + 1] = "rolled " .. roll end
    p.winSub:SetText(table.concat(sub, " - "))
    p.winSub:SetShown(#sub > 0)
    p.winMark:SetShown(not mine)
    p.youWonMark:SetShown(mine)
    p.winName:Show()
    local height = HEADER_H + 10 + (p.winMark:GetHeight() or 18) + 6 + 16 + (mine and 0 or 16) + (#sub > 0 and 15 or 0)
    for _, row in ipairs(p.rows) do fillRow(row, nil) end  -- just the result: no list under it
    return height + PAD + 2
end

-- Roll frames showing or hiding move the window (onto the new topmost frame, or it stays put).
local function hookRollFrame(f)
    if hookedFrames[f] or not f.HookScript then return end
    hookedFrames[f] = true
    local function moved() if activeRoll and rollPanels[activeRoll] then showRollPanel(activeRoll) end end
    f:HookScript("OnShow", moved)
    f:HookScript("OnHide", moved)
end

-- The roll frames on screen: the game's (and the preview's stand-in); the topmost one.
local function topRollFrame()
    local best, bestTop
    local function consider(f)
        if not f then return end
        hookRollFrame(f)
        if f:IsShown() then
            local top = f:GetTop()
            if top and (not bestTop or top > bestTop) then best, bestTop = f, top end
        end
    end
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do consider(_G["GroupLootFrame" .. i]) end
    consider(previewFrame)
    return best
end

-- Is this roll's own roll frame still up (you haven't picked)?
local function ownFrameShown(rollID)
    local f = rollFrame(rollID)
    return f ~= nil and f:IsShown() and true or false
end

-- On top of the topmost roll frame, as wide as it is (at least PANEL_W, centered); with none on
-- screen, where the window last was (it doesn't jump when you pick).
local function placeRollPanel(p)
    local f = topRollFrame()
    if f then
        if p.anchor ~= f then
            p:SetFrameStrata(f:GetFrameStrata())
            p:SetFrameLevel(math.max((f:GetFrameLevel() or 1) - 1, 0))
            p:ClearAllPoints()
            p:SetWidth(math.max(f:GetWidth() or 0, PANEL_W))
            p:SetPoint("BOTTOM", f, "TOP", 0, 2)
            p.anchor = f
        end
        return
    end
    if p.anchor == UIParent then return end
    local left, bottom = p:GetLeft(), p:GetBottom()  -- where it is now, if it was on a roll frame
    if p.anchor and left then lastSpot = { left, bottom, p:GetWidth() } end
    p:ClearAllPoints()
    p:SetFrameStrata("HIGH")
    -- As wide as a roll frame would be (the game's frames have their size even while hidden).
    local rollW = GroupLootFrame1 and GroupLootFrame1:GetWidth() or 0
    p:SetWidth(lastSpot and lastSpot[3] or math.max(rollW, FREE_W))
    if lastSpot then
        p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", lastSpot[1], lastSpot[2])
    else
        p:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 340)
    end
    p.anchor = UIParent
end

local function releasePanel(rollID)
    local p = rollPanels[rollID]
    if p then
        if p.anchor and p.anchor ~= UIParent and p:GetLeft() then lastSpot = { p:GetLeft(), p:GetBottom(), p:GetWidth() } end
        p:Hide()
        p:ClearAllPoints()
        p.anchor = nil
        rollPanels[rollID] = nil
        panelPool[#panelPool + 1] = p
    end
    for i = #rollQueue, 1, -1 do
        if rollQueue[i] == rollID then table.remove(rollQueue, i) end
    end
    if activeRoll == rollID then  -- its turn is over: the next roll in line
        activeRoll = nil
        while #rollQueue > 0 do
            local nextID = table.remove(rollQueue, 1)
            if rolls[nextID] then showRollPanel(nextID) break end
        end
    end
end

local function dim(text) return "|cff999999" .. text .. "|r" end

-- Rows: you, then everyone in the party (upgrades first), each with their pick's icon beside the name.
local function rollLines(r)
    local a, Skin, me = r.a, ns.Skin, short(ns.Plain(UnitName("player")))
    local lines = {}
    local mine
    if not a.gear then mine = ""
    elseif a.me and a.me > 0.05 then mine = Skin:Hex("upgrade") .. gainText(a.me) .. "|r"
    elseif a.me then mine = dim("no upgrade")
    else mine = dim("can't use") end
    lines[1] = { (r.winner and r.winner == me and WON or "") .. "You", mine, r.choices[me or ""], r.rolled[me or ""],
        won = r.winner ~= nil and r.winner == me }
    for _, m in ipairs(a.members or {}) do
        local spec = m.spec and ns:SpecLabel(m.class, m.spec)
        local label = ((r.winner and r.winner == short(m.name)) and WON or "")
            .. ns:ClassColorHex(m.class) .. (m.name or "?") .. "|r"
            .. ((spec and spec ~= "?") and (" " .. dim(spec)) or "")
        local value = (not a.gear and "") or (m.gain and Skin:Hex("upgrade") .. gainText(m.gain) .. "|r")
            or (m.checked and dim("no upgrade")) or dim("not checked")
        local key = short(m.name) or ""
        lines[#lines + 1] = { label, value, r.choices[key], r.rolled[key], won = r.winner ~= nil and r.winner == key }
    end
    return lines
end

function showRollPanel(rollID)
    local r = rolls[rollID]
    if not r then releasePanel(rollID) return end
    if activeRoll and activeRoll ~= rollID and not rolls[activeRoll] then
        releasePanel(activeRoll)  -- its roll went without its window: the next one in line
    end
    if activeRoll and activeRoll ~= rollID then
        -- Another roll has the window: wait in line (its data keeps filling in meanwhile).
        local queued = false
        for _, id in ipairs(rollQueue) do if id == rollID then queued = true end end
        if not queued then rollQueue[#rollQueue + 1] = rollID end
        showRollPanel(activeRoll)  -- "N more rolls waiting", and onto the new roll frame
        return
    end
    activeRoll = rollID
    local p = rollPanels[rollID]
    if not p then
        p = table.remove(panelPool) or newRollPanel()
        rollPanels[rollID] = p
    end
    placeRollPanel(p)  -- first: the notes wrap to the panel's width
    -- The result shows for RESULT_SECONDS from when it's on screen (a queued result waits its turn).
    if r.over and not r.releasing then
        r.releasing = true
        local function done() if rolls[rollID] == r then rolls[rollID] = nil; releasePanel(rollID) end end
        if C_Timer and C_Timer.After then C_Timer.After(RESULT_SECONDS, done) else done() end
    end
    r.detached = not ownFrameShown(rollID)
    if r.over and r.winner then
        p:SetHeight(showWinner(p, r))
        p:Show()
        return
    end
    p.winMark:Hide(); p.youWonMark:Hide(); p.winName:Hide(); p.winItem:Hide(); p.winSub:Hide()
    local lines = rollLines(r)
    local shown = math.min(#lines, #p.rows)
    placeRows(p, -HEADER_H - 4)
    for i, row in ipairs(p.rows) do fillRow(row, i <= shown and lines[i] or nil) end
    local notes = {}
    if r.over then
        if r.winner then
            local mine = r.winner == short(UnitName("player"))
            notes[#notes + 1] = mine and "You won it." or ((r.winnerName or r.winner) .. " won it.")
        elseif r.allPassed then
            notes[#notes + 1] = "Everyone passed."
        else
            notes[#notes + 1] = "The roll is over."
        end
    elseif r.detached then
        notes[#notes + 1] = "Waiting for the others to pick..."
    end
    if #rollQueue > 0 then
        notes[#notes + 1] = #rollQueue == 1 and "1 more roll waiting." or (#rollQueue .. " more rolls waiting.")
    end
    local height = HEADER_H + 4 + shown * ROW_H + PAD
    if #notes > 0 then
        p.note:ClearAllPoints()
        p.note:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -HEADER_H - 4 - shown * ROW_H - 1)
        p.note:SetPoint("RIGHT", p, "RIGHT", -PAD, 0)
        p.note:SetText(table.concat(notes, "\n"))
        p.note:Show()
        height = height + math.max(p.note:GetStringHeight() or 0, #notes * 13) + 2
    else
        p.note:Hide()
    end
    p:SetHeight(height)
    p:Show()
end

-- The roll is over (CANCEL_LOOT_ROLL, or the loot history has a winner / everyone passed): the
-- panel shows the result for RESULT_SECONDS, then goes.
function Party.EndRoll(rollID)
    local r = rolls[rollID]
    if not r then return end
    r.over = true  -- (again for news after the end, like a late winner: a redraw)
    showRollPanel(rollID)  -- on screen: its result countdown starts; queued: when its turn comes
end

Party.ShowRoll = function(rollID) showRollPanel(rollID) end  -- (dev queue test)

---------------------------------------------------------------------------
-- Roll choices from the loot chat lines, read with the game's own message formats
-- (LOOT_ROLL_NEED = "%s has selected Need for: %s", ...), so every client language works.
---------------------------------------------------------------------------
local CHOICE_FORMATS = {  -- specific ones first ("automatically passed" before "passed")
    { "won", "LOOT_ROLL_YOU_WON", true }, { "won", "LOOT_ROLL_WON" },
    -- "Need Roll - 87 for [Item] by Name" (the role bonus one first: it's the longer line)
    { "rolled", "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS" }, { "rolled", "LOOT_ROLL_ROLLED_NEED" },
    { "rolled", "LOOT_ROLL_ROLLED_GREED" }, { "rolled", "LOOT_ROLL_ROLLED_DE" }, { "rolled", "LOOT_ROLL_ROLLED_TRANSMOG" },
    { "pass", "LOOT_ROLL_PASSED_SELF_AUTO" }, { "pass", "LOOT_ROLL_PASSED_AUTO" },
    { "pass", "LOOT_ROLL_PASSED_AUTO_FEMALE" }, { "need", "LOOT_ROLL_NEED_SELF" },
    { "greed", "LOOT_ROLL_GREED_SELF" }, { "disenchant", "LOOT_ROLL_DISENCHANT_SELF" },
    { "pass", "LOOT_ROLL_PASSED_SELF" }, { "need", "LOOT_ROLL_NEED" }, { "greed", "LOOT_ROLL_GREED" },
    { "disenchant", "LOOT_ROLL_DISENCHANT" }, { "pass", "LOOT_ROLL_PASSED" },
}
local choicePatterns = {}

-- "%s has selected Need for: %s" -> "^(.+) has selected Need for: (.+)$" (also "%1$s", "%d").
function Party.FormatToPattern(fmt)
    fmt = fmt:gsub("%%%d%$s", "\001"):gsub("%%s", "\001"):gsub("%%d", "\002")
    fmt = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
    return "^" .. fmt:gsub("\001", "(.+)"):gsub("\002", "(%%d+)") .. "$"
end

-- kind ("need"...), player name (nil = you), item link; or nil when it isn't a roll choice.
function Party.ParseChoice(msg)
    for _, c in ipairs(CHOICE_FORMATS) do
        local fmt = _G[c[2]]
        if type(fmt) == "string" and fmt ~= "" then
            local pat = choicePatterns[fmt]  -- compiled once per format string
            if not pat then pat = Party.FormatToPattern(fmt); choicePatterns[fmt] = pat end
            local caps = { msg:match(pat) }
            if #caps > 0 then return c[1], caps, (c[3] or c[2]:find("SELF")) and true or false end
        end
    end
end

local function itemString(link)
    return type(link) == "string" and link:match("item:[%-%d:]+") or nil
end

---------------------------------------------------------------------------
-- Roll picks from the loot history (C_LootHistory, WoW: Forever and other modern clients): it
-- updates a drop (LOOT_HISTORY_UPDATE_DROP) on every pick, with every eligible player's state.
-- A drop is tied to a roll by its item; two copies of one item go to the rolls in order.
---------------------------------------------------------------------------
local kindOfState  -- Enum.EncounterLootDropRollState value -> "need"/"greed"/"disenchant"/"pass" (first use)
local function stateKind(state)
    if not kindOfState then
        kindOfState = {}
        local byName = { NeedMainSpec = "need", NeedOffSpec = "need", Greed = "greed", Transmog = "greed",
            Disenchant = "disenchant", Pass = "pass" }
        for name, value in pairs(Enum and Enum.EncounterLootDropRollState or {}) do
            if byName[name] then kindOfState[value] = byName[name] end
        end
    end
    return state and kindOfState[state]
end

local function plainOf(v, kind)
    v = ns.Plain(v)
    return type(v) == kind and v or nil
end

local function dropFinished(drop)
    return type(drop.winner) == "table" or plainOf(drop.allPassed, "boolean") == true
end

-- Every pick in a drop onto its roll (the history is the whole truth: it replaces what we had).
local function readDrop(rollID, drop)
    local r = rolls[rollID]
    if not r or type(drop.rollInfos) ~= "table" then return end
    local me = short(UnitName("player"))
    for _, info in ipairs(drop.rollInfos) do
        local kind = stateKind(plainOf(info.state, "number"))
        local name = plainOf(info.isSelf, "boolean") and me or short(plainOf(info.playerName, "string"))
        -- Added to what we have: an unreadable or not-yet-shown pick never wipes one from chat.
        if kind and name then
            if not r.choices[name] then r.order[#r.order + 1] = name end
            r.choices[name] = kind
        end
        local roll = plainOf(info.roll, "number")
        if name and roll and roll > 0 then r.rolled[name] = roll end
    end
    local w = type(drop.winner) == "table" and drop.winner
    if w then
        r.winnerName = cleanName(plainOf(w.playerName, "string"))
        r.winner = plainOf(w.isSelf, "boolean") and me or short(r.winnerName)
        r.winnerClass = plainOf(w.playerClass, "string")
        r.winnerRoll = plainOf(w.roll, "number")
    end
    r.allPassed = plainOf(drop.allPassed, "boolean") == true
    if r.winner or r.allPassed then Party.EndRoll(rollID) else showRollPanel(rollID) end
end

-- Which roll each history drop went to ("encounter:list" -> rollID). Kept after the roll goes, so
-- a late update of a finished drop can't land on another roll of the same item.
local dropOwner, dropOwners = {}, 0
local function claimDrop(key, rollID)
    if dropOwners >= 200 then wipe(dropOwner); dropOwners = 0 end
    dropOwner[key], dropOwners = rollID, dropOwners + 1
    rolls[rollID].dropKey = key
end

-- Two rolls of the same item start in the same frame (same time): the lower roll ID came first.
local function older(a, b)
    local ra, rb = rolls[a], rolls[b]
    if ra.at ~= rb.at then return ra.at < rb.at end
    return tostring(a) < tostring(b)
end

-- The roll a drop belongs to: the one it went to before, else the oldest roll on that item without one.
local function rollForDrop(key, link)
    local owner = dropOwner[key]
    if owner then return rolls[owner] and owner or nil end  -- nil: that roll is gone, ignore the update
    local best
    for rollID, r in pairs(rolls) do
        if not r.dropKey and rollHasItem(r, link) and (not best or older(rollID, best)) then
            best = rollID
        end
    end
    if best then claimDrop(key, best) end
    return best
end

function Party.OnLootHistoryDrop(encounterID, lootListID)
    if not next(rolls) or not (C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then return end
    encounterID, lootListID = plainOf(encounterID, "number"), plainOf(lootListID, "number")
    if not (encounterID and lootListID) then return end
    local drop = C_LootHistory.GetSortedInfoForDrop(encounterID, lootListID)
    if type(drop) ~= "table" then return end
    local key = encounterID .. ":" .. lootListID
    local rollID = rollForDrop(key, plainOf(drop.itemHyperlink, "string"))
    if rollID then readDrop(rollID, drop) end
end

-- A new roll's drop may already be in the history (picks made before our roll frame showed).
function Party.FindDropForRoll(rollID)
    local r = rolls[rollID]
    if not r or not (C_LootHistory and C_LootHistory.GetAllEncounterInfos and C_LootHistory.GetSortedDropsForEncounter) then
        return
    end
    for _, enc in ipairs(C_LootHistory.GetAllEncounterInfos() or {}) do
        local encounterID = plainOf(enc.encounterID, "number")
        for _, drop in ipairs(encounterID and C_LootHistory.GetSortedDropsForEncounter(encounterID) or {}) do
            -- WoW: Forever names the field lootListKey.
            local listID = plainOf(drop.lootListID or drop.lootListKey, "number")
            local link = plainOf(drop.itemHyperlink, "string")
            if listID and link and rollHasItem(r, link) and not dropFinished(drop) then
                local key = encounterID .. ":" .. listID
                if not dropOwner[key] then
                    claimDrop(key, rollID)
                    readDrop(rollID, C_LootHistory.GetSortedInfoForDrop(encounterID, listID) or drop)
                    return
                end
            end
        end
    end
end

function Party.OnLootChat(msg)
    msg = ns.Plain(msg)
    if type(msg) ~= "string" or not next(rolls) then return end
    local kind, caps, isSelf = Party.ParseChoice(msg)
    if not kind then return end
    -- Forever's lines name their loot history drop ("|HlootHistory:21766659|h"): when we know which
    -- roll that drop is, the line goes there and nowhere else.
    local only
    local listID = msg:match("|HlootHistory:(%d+)|h")
    if listID then
        for key, rollID in pairs(dropOwner) do
            if key:match(":(%d+)$") == listID then
                if not rolls[rollID] then return end  -- a roll that's gone
                only = rollID
            end
        end
    end
    -- Results (the winner, roll numbers) still count after the roll ended, while its window shows.
    local result = kind == "won" or kind == "rolled"
    -- The roll on that item where this player hasn't picked yet (two of the same item can drop).
    local best, name, raw
    for i, cap in ipairs(caps) do
        for rollID, r in pairs(rolls) do
            if rollHasItem(r, cap) and (result or not r.over) and (not only or rollID == only) then
                local who, text
                if isSelf then who, text = short(UnitName("player")), UnitName("player")
                else
                    for j, other in ipairs(caps) do
                        if j ~= i and not other:match("^%d+$") then who, text = short(other), other end
                    end
                end
                -- A pick goes to a roll this player hasn't picked in, a roll number to one they haven't
                -- rolled in; a win to a roll without a winner yet.
                local free
                if kind == "won" then free = not r.winner
                elseif kind == "rolled" then free = not r.rolled[who or ""]
                else free = not r.choices[who or ""] end
                if who and free and (not best or older(rollID, best)) then best, name, raw = rollID, who, text end
            end
        end
    end
    if not best then return end
    if kind == "rolled" then
        local number
        -- The roll is the last number: Forever's lines start with the loot history's link ID
        -- ("|HlootHistory:30859267|h[Loot]|h: Greed Roll - 45 for ...").
        for _, cap in ipairs(caps) do
            local n = tonumber(cap:match("^%d+$"))
            if n and n >= 1 and n <= 100 then number = n end
        end
        if number then rolls[best].rolled[name] = number; showRollPanel(best) end
        return
    end
    if kind == "won" then
        local r = rolls[best]
        r.winner, r.winnerName = name, cleanName(raw)
        Party.EndRoll(best)
        return
    end
    local r = rolls[best]
    r.choices[name] = kind
    r.order[#r.order + 1] = name
    showRollPanel(best)
end

function Party.OnLootRoll(rollID, rollTime)
    if GearGuideDB and GearGuideDB.lootRollHelp == false then return end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    if not link then return end
    local a = Party.Assess(link)
    local t = GetTime and GetTime() or 0
    for id, r in pairs(rolls) do if t - r.at > 600 then rolls[id] = nil; releasePanel(id) end end  -- long over
    local _, rollName = nil, nil
    if GetLootRollItemInfo then _, rollName = GetLootRollItemInfo(rollID) end
    rolls[rollID] = { item = itemString(link), link = ns.Plain(link), name = ns.Plain(rollName) or bracketName(link), a = a,
        choices = {}, order = {}, rolled = {}, at = t, frame = rollFrame(rollID) }
    -- The roll is over at the latest when its timer runs out (rollTime: milliseconds).
    local r = rolls[rollID]
    local secs = (tonumber(ns.Plain(rollTime)) or 60000) / 1000
    if C_Timer and C_Timer.After then
        C_Timer.After(secs + 1, function() if rolls[rollID] == r then Party.EndRoll(rollID) end end)
    end
    showRollPanel(rollID)
    pcall(Party.FindDropForRoll, rollID)
    local who = Party.Summary(a)
    if #who > 0 then
        local note = a.unchecked > 0 and string.format(" |cff999999(%d not checked yet)|r", a.unchecked) or ""
        ns.Print(link .. " is an upgrade for " .. table.concat(who, ", ") .. "." .. note)
    end
end

-- resize: old clients (a hook after SetLootRollItem, the tooltip already sized). Newer ones add the
-- lines from the item tooltip post-call (Tooltip.lua), before the game sizes it: no tip:Show() from
-- GearGuide inside the game's tooltip code.
local function addRollTooltip(tip, rollID, resize)
    if GearGuideDB and GearGuideDB.lootRollHelp == false then return end
    local link = GetLootRollItemLink and ns.Plain(GetLootRollItemLink(rollID))
    if type(link) ~= "string" then return end
    local a = Party.Assess(link)
    if not a.item or not ns.EQUIPLOC_GROUP[a.item.eq or ""] then return end
    tip:AddLine(" ")
    local who = Party.Summary(a)
    if #who > 0 then
        tip:AddLine("GearGuide: upgrade for", 0.2, 1, 0.6)
        for _, line in ipairs(who) do tip:AddLine("  " .. line, 1, 1, 1) end
    else
        tip:AddLine("GearGuide: not an upgrade for anyone checked", 0.6, 0.6, 0.6)
    end
    if a.unchecked > 0 then
        tip:AddLine(string.format("%d party member%s not checked yet (out of inspect range)", a.unchecked,
            a.unchecked == 1 and "" or "s"), 0.6, 0.6, 0.6, true)
    end
    if resize then tip:Show() end
end

-- The roll an item tooltip belongs to: its owner is a roll frame's icon (or the frame), which has
-- the rollID. nil for every other item tooltip.
function Party.RollTooltipLines(tip)
    local owner = tip and tip.GetOwner and tip:GetOwner()
    for _ = 1, 2 do
        if type(owner) ~= "table" then return end
        local id = ns.Plain(rawget(owner, "rollID"))
        if type(id) == "number" then addRollTooltip(tip, id, false) return end
        owner = owner.GetParent and owner:GetParent()
    end
end

---------------------------------------------------------------------------
-- Preview (/gg rollpreview, Settings > Loot roll help > Preview): a stand-in roll window with
-- GearGuide's window on top, drawn by the same code as a real roll. Sample party members pick
-- Need and Greed over a few seconds; your own Need/Greed/Pass buttons pick for you. Nothing is
-- rolled: Blizzard's real roll frames are never shown or touched.
---------------------------------------------------------------------------
local PREVIEW_ITEM = 14146  -- Gloves of Spell Mastery: an icon and a name every client has
local PREVIEW_SECONDS = 30
local previewToken = 0

function Party.StopPreview()
    previewToken = previewToken + 1
    rolls[PREVIEW] = nil
    releasePanel(PREVIEW)
    if previewFrame then previewFrame:Hide() end
end

local function pickForMe(kind)
    local r = rolls[PREVIEW]
    local me = short(UnitName("player"))
    if not r or not me then return end
    if r.choices[me] then return end
    r.order[#r.order + 1] = me
    r.choices[me] = kind
    showRollPanel(PREVIEW)
    -- Like the game: your roll window goes, GearGuide's stays until the roll is over.
    previewFrame:Hide()
    local token = previewToken
    C_Timer.After(3, function()
        if token ~= previewToken or rolls[PREVIEW] ~= r then return end
        if kind == "need" then  -- your Need wins: YOU WON!
            r.winner, r.winnerRoll = me, 94
        else  -- else the sample Need does
            r.winner, r.winnerName, r.winnerRoll = "shana", "Shana", 87
            if not r.choices.shana then r.choices.shana = "need"; r.order[#r.order + 1] = "shana" end
        end
        -- Everyone's rolls (a pass doesn't roll).
        local sample = { need = 94, greed = 52, disenchant = 38 }
        r.rolled[me] = sample[kind]
        r.rolled.shana, r.rolled.bort = 87, 63
        Party.EndRoll(PREVIEW)
    end)
end

local function makePreviewFrame()
    local Skin = ns.Skin
    local f = CreateFrame("Frame", "GearGuideRollPreview", UIParent, "BackdropTemplate")
    f:SetSize(280, 58)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 280)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    Skin:SetBackdrop(f, "panel", "border")
    -- Drag it around to see the GearGuide window in other spots.
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(38, 38)
    f.icon:SetPoint("LEFT", f, "LEFT", 10, 0)
    f.name = Skin:Text(f, Skin.SIZE.normal, "text")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -2)
    f.name:SetPoint("RIGHT", f, "RIGHT", -96, 0)
    f.name:SetWordWrap(false)
    local hint = Skin:Text(f, Skin.SIZE.small, "textDim")
    hint:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 2)
    hint:SetText("Preview: nothing is rolled")

    local x = -26
    for _, kind in ipairs({ "pass", "greed", "need" }) do  -- right to left, like the game's
        local b = CreateFrame("Button", nil, f)
        b:SetSize(26, 26)
        b:SetPoint("RIGHT", f, "RIGHT", x, 0)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        Party.SetChoiceIcon(t, kind)
        b:SetScript("OnClick", function() pickForMe(kind) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(kind:sub(1, 1):upper() .. kind:sub(2), 1, 1, 1)
            GameTooltip:AddLine("Your pick in the preview (nothing is rolled).", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        x = x - 28
    end
    local close = Skin:IconButton(f, "x", 16)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
    close:SetScript("OnClick", Party.StopPreview)
    f:Hide()
    return f
end

-- Sample party of five: real classes and specs, made-up names and gains.
local function previewAssessment()
    local mine = ns:GetPlayerClass()
    local function member(name, class, gain, unchecked)
        local specs = ns:GetSpecs(class) or {}
        return { name = name, class = class, spec = (not unchecked) and specs[1] and specs[1].key or nil,
            gain = gain, checked = not unchecked }
    end
    local list = {
        member("Shana", mine == "MAGE" and "PRIEST" or "MAGE", 8.1),
        member("Bort", mine == "WARRIOR" and "PALADIN" or "WARRIOR", 3.6),
        member("Elwyn", "ROGUE", nil),
        member("Mirra", "DRUID", nil, true),  -- out of inspect range so far
    }
    local others = {}
    for _, m in ipairs(list) do
        if m.gain then others[#others + 1] = { name = m.name, class = m.class, spec = m.spec, gain = m.gain } end
    end
    return { me = 12.4, members = list, others = others, unchecked = 1, inParty = true, gear = true }
end

Party.SampleAssessment = previewAssessment  -- (dev queue test)

function Party.Preview()
    Party.StopPreview()
    if not previewFrame then previewFrame = makePreviewFrame() end
    local id = PREVIEW_ITEM
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    previewFrame.icon:SetTexture(icon or 134400)
    local item = ns:GetItem(id)
    previewFrame.name:SetText("|cffa335ee" .. (item and item.n or "Gloves of Spell Mastery") .. "|r")
    local itemName = item and item.n or "Gloves of Spell Mastery"
    rolls[PREVIEW] = { item = "item:" .. id, name = itemName, a = previewAssessment(), choices = {}, order = {}, rolled = {},
        link = "|cffa335ee|Hitem:" .. id .. "::::::::|h[" .. itemName .. "]|h|r",
        at = GetTime and GetTime() or 0, preview = true }
    previewFrame:Show()
    showRollPanel(PREVIEW)
    -- The sample party picks over a few seconds, like a real roll filling in.
    local token = previewToken
    local function pick(delay, name, kind)
        C_Timer.After(delay, function()
            local r = rolls[PREVIEW]
            if token ~= previewToken or not r then return end
            r.choices[short(name)] = kind
            r.order[#r.order + 1] = short(name)
            showRollPanel(PREVIEW)
        end)
    end
    if C_Timer and C_Timer.After then
        pick(1.5, "Shana", "need")
        pick(3, "Bort", "greed")
        pick(4.5, "Elwyn", "pass")
        C_Timer.After(PREVIEW_SECONDS, function() if token == previewToken then Party.StopPreview() end end)
    end
end

function ns:PreviewLootRoll() Party.Preview() end

---------------------------------------------------------------------------
-- Inspect window button
---------------------------------------------------------------------------
local inspectButton
local function addInspectButton()
    if inspectButton or not InspectFrame then return end
    local Skin = ns.Skin
    inspectButton = Skin:Button(InspectFrame, "Inspect in GearGuide", nil, 22)
    -- Forever's Inspect window has slots right down to its edges, so the button
    -- hangs just under the bottom-right corner (the tabs hang under the left).
    inspectButton:SetPoint("TOPRIGHT", InspectFrame, "BOTTOMRIGHT", -4, -2)
    inspectButton:SetFrameStrata("HIGH")
    -- The text can measure short while the Inspect UI is still loading: re-fit on show.
    inspectButton:FitText(140)
    inspectButton:HookScript("OnShow", function(self) self:FitText(140) end)
    inspectButton:SetScript("OnClick", function()
        local unit = InspectFrame.unit or "target"
        local ok, msg = ns:SimSaveUnitGear(unit)
        if ok then
            ns.Print("Build saved: " .. msg .. ". It's open in the Build Simulator.")
            ns:ShowWindow("simulator")
        else
            ns.Print(msg)
        end
    end)
    inspectButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Inspect in GearGuide", 1, 1, 1)
        GameTooltip:AddLine("Opens this player's gear in the Build Simulator, saved as a build, so you can try it on "
            .. "and see where to get it.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    inspectButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- /gg inspect: the target's gear into the Build Simulator.
function ns:InspectTarget()
    if not exists("target") or not isPlayer("target") then
        ns.Print("Target a player first.")
        return
    end
    if UnitIsUnit and Plain(UnitIsUnit("target", "player")) then
        ns:SimResetToEquipped()
        ns:ShowWindow("simulator")
        return
    end
    local started = Party.Inspect("target", function(unit)
        local ok, msg = ns:SimSaveUnitGear(unit)
        ns.Print(ok and ("Build saved: " .. msg .. ". It's open in the Build Simulator.") or msg)
        if ok then ns:ShowWindow("simulator") end
    end)
    if not started then ns.Print("Can't inspect them right now (too far away, or in combat).") end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "INSPECT_READY", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CHAT_MSG_LOOT", "LOOT_HISTORY_UPDATE_DROP",
    "GROUP_ROSTER_UPDATE", "ADDON_LOADED", "PLAYER_LOGIN" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "INSPECT_READY" then
        if pending and Plain(arg1) == pending.guid then
            local p = pending
            pending = nil
            if guidOf(p.unit) == p.guid then
                readUnit(p.unit)
                if p.callback then p.callback(p.unit) end
            end
            -- Leave the game's own Inspect window its data; otherwise let the client forget it.
            if not inspectWindowOpen() and ClearInspectPlayer then ClearInspectPlayer() end
        elseif InspectFrame and InspectFrame.unit and guidOf(InspectFrame.unit) == Plain(arg1) and Plain(arg1) ~= nil then
            readUnit(InspectFrame.unit)  -- the player inspected someone: free gear data for us
            addInspectButton()
        end
    elseif event == "START_LOOT_ROLL" then
        local rollID, rollTime = arg1, arg2
        -- The roll frame gets its rollID right after this event.
        if C_Timer and C_Timer.After then C_Timer.After(0, function() Party.OnLootRoll(rollID, rollTime) end)
        else Party.OnLootRoll(rollID, rollTime) end
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        pcall(Party.OnLootHistoryDrop, arg1, arg2)  -- roll picks; never an error for the player
    elseif event == "CHAT_MSG_LOOT" then
        pcall(Party.OnLootChat, arg1)  -- older clients: picks from the chat lines
    elseif event == "CANCEL_LOOT_ROLL" then
        -- Fires when YOU have rolled (WoW: Forever), not when the roll is over: the panel stays.
        -- The end comes from the loot history (a winner) or the roll's own timer (OnLootRoll).
        local r = rolls[arg1]
        if r and activeRoll == arg1 then showRollPanel(arg1) end  -- "Waiting for the others..."
    elseif event == "GROUP_ROSTER_UPDATE" then
        local keep = {}
        for _, u in ipairs(partyUnits()) do keep[guidOf(u) or ""] = true end
        for guid in pairs(members) do if not keep[guid] then members[guid] = nil end end
        updateTicker()
    elseif event == "ADDON_LOADED" and arg1 == "Blizzard_InspectUI" then
        addInspectButton()
    elseif event == "PLAYER_LOGIN" then
        addInspectButton()
        updateTicker()
        local postCalls = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        if not postCalls and GameTooltip and GameTooltip.SetLootRollItem and hooksecurefunc then
            hooksecurefunc(GameTooltip, "SetLootRollItem", function(tip, rollID) pcall(addRollTooltip, tip, rollID, true) end)
        end
    end
end)

Party.members = members  -- (tests)
