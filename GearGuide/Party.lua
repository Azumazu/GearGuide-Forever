local _, ns = ...

---------------------------------------------------------------------------
-- Group gear and loot rolls. GearGuide reads what nearby party or raid members wear through the
-- game's normal Inspect (one member at a time, out of combat, in inspect range), so it works
-- whether they use GearGuide or not. When a group loot roll starts, a small panel on top of the
-- roll frame shows what the item is worth to you and to each group member it's an upgrade for,
-- and the same is printed (to you only) in chat.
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

-- The same name as a key, lower case; so a name from chat, the loot history and the group all
-- match. WoW: Forever names have a surname: the loot history and chat say "Hitang Eruz", the
-- group list (UnitName) just "Hitang". The first word is in both.
local function short(name)
    name = cleanName(name)
    return name and name:lower():match("^(%S+)") or nil
end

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

-- The other players in your group: party1-4, or in a raid raid1-40 (Forever's raids roll too).
local function groupUnits()
    local out = {}
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if exists(u) and isPlayer(u) and not (raid and UnitIsUnit and Plain(UnitIsUnit(u, "player"))) then
            out[#out + 1] = u
        end
    end
    return out
end

-- Every few seconds: inspect one group member whose gear is unknown or old, if they're in range.
local function tick()
    if not (UnitGUID and NotifyInspect and CanInspect) then return end  -- no Inspect in this client
    if pending and now() - pending.at < INSPECT_TIMEOUT then return end
    pending = nil
    if inspectWindowOpen() or (InCombatLockdown and InCombatLockdown()) then return end
    for _, u in ipairs(groupUnits()) do
        local m = members[guidOf(u) or ""]
        local stale = not m or not m.at or now() - m.at > REFRESH_AFTER
        local inRange = connected(u) and (not CheckInteractDistance or Plain(CheckInteractDistance(u, 1)))
        if stale and inRange and Party.Inspect(u) then return end
    end
end

-- The inspect ticker runs only in a group (solo has no one to inspect).
local ticker
local function updateTicker()
    local party = IsInGroup and IsInGroup()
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

-- gain (number) or nil; links: { [slot] = link } of what they wear. perSlot (optional table):
-- for rings and trinkets, filled with each slot's own gain, top slot first:
-- { { slot = 11, gain = n, worn = item or nil }, ... }.
function Party.Gain(item, class, specKey, level, links, perSlot)
    if not item or not item.eq then return nil end
    if (item.rl or 0) > (level or 1) or not ns:IsUsable(item, class, level) then return nil end
    if not ns.WeaponTypeAllowed(item, class, specKey, level) then return nil end
    local setup = ns:WeaponSetup(class, specKey, level)
    local groups = ns:GroupsForItem(item, setup)
    if not groups then return nil end
    local weights, ctx = context(class, specKey, level)
    ctx.wornSets = ns.SetCounts and ns:SetCounts(links) or nil  -- set bonuses from what they wear
    local score = ns:Score(item, weights, ctx)
    if score <= 0 then return nil end
    local hands
    if ns.HandBaseline and (groups[1] == "MAINHAND" or groups[1] == "OFFHAND") then
        local main, off = wornItem(links[16]), wornItem(links[17])
        hands = { main = main and ns:Score(main, weights, ctx) or 0, off = off and ns:Score(off, weights, ctx) or 0,
            twoHand = main ~= nil and main.eq == "INVTYPE_2HWEAPON" }
    end
    local best
    for _, key in ipairs(groups) do
        local g = ns.SLOT_GROUP_BY_KEY[key]
        local base = ns.HandBaseline and ns.HandBaseline(key, item.eq, hands, setup)
        local inv = base == nil and g and g.inv or {}
        for _, slot in ipairs(inv) do
            local worn = wornItem(links[slot])
            local s = worn and ns:Score(worn, weights, ctx) or 0
            if base == nil or s < base then base = s end
            if perSlot and #inv > 1 then perSlot[#perSlot + 1] = { slot = slot, gain = score - s, worn = worn } end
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
function Party.MyGain(link, item, perSlot)
    item = item or Party.ItemFor(link)
    if not item then return nil end
    return Party.Gain(item, ns:GetPlayerClass(), ns:GetPlayerSpec(), UnitLevel("player"), myLinks(), perSlot)
end

-- For a loot roll: { me = gain or nil, others = { {name, class, gain}, ... }, unchecked = n,
-- members (a party: all of them), gains = { [key] = gain, or false: checked, no upgrade } }
function Party.Assess(link)
    local item = Party.ItemFor(link)
    -- gear: equippable gear GearGuide knows (gains are only worked out for that).
    local gear = item and item.eq and ns.EQUIPLOC_GROUP[item.eq] and true or false
    local out = { others = {}, unchecked = 0, item = item, gear = gear, gains = {} }
    if gear then out.me = Party.MyGain(link, item) end
    local units = groupUnits()
    local raid = IsInRaid and IsInRaid()
    out.inParty = #units > 0
    -- Everyone in the party: { name, class, spec, gain (nil: no upgrade), checked }. Not in a raid:
    -- its window lists the ones who pick, and the ones it's an upgrade for (gains).
    out.members = {}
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
        local name = ns.Plain(UnitName(u)) or (m and m.name)
        local key = short(name)
        if key and gear and m and m.links then out.gains[key] = gain or false end
        if not raid then
            out.members[#out.members + 1] = { name = name, class = class or (m and m.class),
                spec = m and m.spec, gain = gain, checked = m and m.links and true or false }
        end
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

-- Lines for the roll tooltip and the chat summary: the biggest SUMMARY_MAX upgrades (a raid can have many).
local SUMMARY_MAX = 5
function Party.Summary(a)
    local parts = {}
    if a.me and a.me > 0.05 then parts[#parts + 1] = "you (" .. gainText(a.me) .. ")" end
    for i, o in ipairs(a.others) do
        if i > SUMMARY_MAX then parts[#parts + 1] = (#a.others - SUMMARY_MAX) .. " more" break end
        parts[#parts + 1] = string.format("%s (%s, %s)", o.name or "?", classLabel(o.class), gainText(o.gain))
    end
    return parts
end

---------------------------------------------------------------------------
-- Group loot rolls: a small window on the roll frame, the roll tooltip, and one chat line per roll.
---------------------------------------------------------------------------
local PREVIEW = "preview"  -- the preview's roll (Party.Preview): its own stand-in roll window
local previewFrame

local standIns  -- (below)

-- A roll's roll frame: the game's (GroupLootFrame1..N, and any more its container keeps), or a UI
-- addon's that replaces them: EllesmereUI's loot list rows, else any frame that keeps the roll in
-- .rollID or .data.rollID (ElvUI-style frames), found by a scan of all frames (a few at most per
-- roll). Only read: nothing is ever written on these frames.
local found = {}  -- [rollID] = a UI addon's roll frame found for it
local scans = {}  -- [rollID] = { n = scans done, at = GetTime() of the last }
local MAX_SCANS, SCAN_GAP = 3, 0.5

local function frameRoll(f)
    if type(f) ~= "table" then return nil end
    local id = rawget(f, "rollID")
    if id == nil then
        local d = rawget(f, "data")
        if type(d) == "table" then id = rawget(d, "rollID") end
    end
    return ns.Plain(id)
end

local function visible(f)
    if f.IsForbidden and f:IsForbidden() then return false end
    return f:IsVisible() and true or false
end

local function scanFor(rollID)
    if not EnumerateFrames then return nil end
    local s = scans[rollID] or { n = 0, at = -SCAN_GAP }
    scans[rollID] = s
    local now = GetTime and GetTime() or 0
    if s.n >= MAX_SCANS or now - s.at < SCAN_GAP then return nil end
    s.n, s.at = s.n + 1, now
    local f = EnumerateFrames()
    while f do
        if frameRoll(f) == rollID then
            local ok, shown = pcall(visible, f)
            if ok and shown then return f end
        end
        f = EnumerateFrames(f)
    end
end

local function rollFrame(rollID)
    if rollID == PREVIEW then return previewFrame end
    if standIns[rollID] then return standIns[rollID] end
    local hidden  -- one holding the roll but hidden (you picked): used if no shown one has it
    local function try(f)
        if f and frameRoll(f) == rollID then
            if visible(f) then
                scans[rollID] = { n = MAX_SCANS, at = 0 }  -- it had a frame: no scans for it later
                return f
            end
            hidden = hidden or f
        end
    end
    local f = try(found[rollID])
    if f then return f end
    local c = _G.GroupLootContainer
    local n = math.max(NUM_GROUP_LOOT_FRAMES or 4, type(c) == "table" and tonumber(ns.Plain(rawget(c, "maxIndex"))) or 0)
    for i = 1, n do
        f = try(_G["GroupLootFrame" .. i])
        if f then return f end
    end
    local extra = type(c) == "table" and rawget(c, "rollFrames")
    if type(extra) == "table" then
        for _, rf in pairs(extra) do
            f = try(rf)
            if f then return f end
        end
    end
    local list = _G.EllesmereUILootRolls
    if type(list) == "table" and list.GetChildren then
        for _, row in ipairs({ list:GetChildren() }) do
            f = try(row)
            if f then found[rollID] = f return f end
        end
    end
    if hidden then return hidden end
    f = scanFor(rollID)
    if f then found[rollID] = f end
    return f
end

-- A small window for every roll, styled like the main window (theme, custom colors, border style).
-- Minimized it's one bar on top of the roll's own roll frame: how many picked Need, Greed,
-- Disenchant and Pass and how many are still choosing (the game's roll icons), and the roll closest
-- to winning. With the mouse over it, it opens up (smoothly, upward) into the full window: what the
-- item is worth to you and to each party member, everyone's pick and roll. Once you've picked and the
-- roll frame is gone, the bars join up into one column (an item name row on each) where the roll
-- frames were, until each roll is over and has shown its winner for RESULT_SECONDS.
-- Kept in our own tables: writing fields onto Blizzard's frames can taint them. Panels are parented
-- to UIParent and reused.
local rollPanels = {}
Party.rollPanels = rollPanels  -- (tests)
local panelPool = {}
local hookedFrames = setmetatable({}, { __mode = "k" })
local RESULT_SECONDS = 8
local EXPAND_SECONDS = 0.15  -- minimized <-> full window
local lastSpot         -- { left, bottom, width }: where the lowest bar on a roll frame was, for the column
local showRollPanel, layoutPanels
local WON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t "
local WAITING_ICON = "Interface\\RaidFrame\\ReadyCheck-Waiting"
-- Stand-in roll frames (the preview's, the dev test's): [rollID] = frame (declared above rollFrame).
standIns = {}
function Party.SetStandInFrame(rollID, frame) standIns[rollID] = frame end

-- [rollID] = { item = "item:...", a = assessment, choices = { [name] = "need"|"greed"|"disenchant"|"pass" },
--              order = { names in the order they chose }, at = GetTime() }
local rolls = {}
Party.rolls = rolls  -- (tests)

local PANEL_W, HEADER_H, ROW_H, PAD, ICON, MAX_ROWS = 200, 20, 16, 7, 14, 4  -- a party: you + 4
local OTHERS_MAX = 10  -- a raid: the top 10 rolls besides you and the party; the rest is "+N more"
local FREE_W = 280  -- with no roll frame to take the width from
local BAR_H, ITEM_H = 20, 16  -- the minimized bar; its item name row once the roll frame is gone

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

-- A player's full name as the loot history or chat writes it (Forever's unit names lack the surname).
local function keepName(r, key, raw)
    local name = key and cleanName(raw)
    if name and short(name) == key then
        r.names = r.names or {}
        r.names[key] = name
    end
end

-- Everyone in your raid (or party) by key: { name, class }. Names and class colors for the ones the
-- party list doesn't have (in a raid it's empty).
local function roster()
    local out = {}
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if exists(u) then
            local name = cleanName(UnitName(u))
            local key = short(name)
            if key then
                local _, class = UnitClass(u)
                out[key] = { name = name, class = ns.Plain(class) }
            end
        end
    end
    return out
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
        row.icon:SetPoint("TOPLEFT", p.inner, "TOPLEFT", PAD, top - (i - 1) * ROW_H)
    end
end

-- Minimized <-> full window: the height eases between the two, the full window's content fades in
-- above the bar (clipped, so it unfolds upward). t: 0 minimized, 1 open.
local function applyProgress(p, t)
    p.progress = t
    local e = t * t * (3 - 2 * t)  -- smoothstep
    p:SetHeight((p.minH or BAR_H) + ((p.fullH or BAR_H) - (p.minH or BAR_H)) * e)
    p.body:SetAlpha(e)
    p.body:SetShown(t > 0)
    if t == 0 and p.baseStrata then  -- back under the roll frames above it
        p:SetFrameStrata(p.baseStrata)
        if p.baseLevel then p:SetFrameLevel(p.baseLevel) end
    end
end
Party.ApplyRollProgress = applyProgress  -- (tests)

local function animate(p, elapsed)
    local goal = p.hover and 1 or 0
    local step = (tonumber(elapsed) or 0) / EXPAND_SECONDS
    local t = (p.progress or 0) < goal and math.min(goal, p.progress + step) or math.max(goal, (p.progress or 0) - step)
    applyProgress(p, t)
    if t == goal then p:SetScript("OnUpdate", nil) end
end

local function setHover(p, on)
    p.hover = on
    if on then p:SetFrameStrata("FULLSCREEN_DIALOG") end  -- open: over the roll frames above it
    if (on and 1 or 0) ~= (p.progress or 0) then p:SetScript("OnUpdate", animate) end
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

-- One more row (name, roll, value) under the header.
local function addRow(p)
    local Skin, inner = ns.Skin, p.inner
    local icon = inner:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    local name = Skin:Text(inner, Skin.SIZE.small, "text")
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetPoint("RIGHT", inner, "RIGHT", -PAD - 60 - ROLL_W, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    -- The number they rolled, in gold, between the name and what the item is worth to them.
    local roll = Skin:StrongText(inner, Skin.SIZE.small, "accent")
    roll:SetPoint("RIGHT", inner, "RIGHT", -PAD - 60, 0)
    roll:SetPoint("TOP", icon, "TOP", 0, 0)
    roll:SetJustifyH("RIGHT")
    local value = Skin:Text(inner, Skin.SIZE.small, "text")
    value:SetPoint("RIGHT", inner, "RIGHT", -PAD, 0)
    value:SetPoint("TOP", icon, "TOP", 0, 0)
    value:SetJustifyH("RIGHT")
    p.rows[#p.rows + 1] = { icon = icon, name = name, roll = roll, value = value }
end

-- The ones always shown first, so one turning up (or going) never moves them.
local BAR_KINDS = { "need", "greed", "pass", "disenchant", "waiting" }

local function newRollPanel()
    local Skin = ns.Skin
    local p = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    -- The main window's backdrop: theme and custom colors, border style, a light vignette.
    Skin:WindowBackdrop(p, { vignette = 18 })
    -- The mouse over it opens it up; clicks still pass through to whatever is under it.
    p:EnableMouse(true)
    if p.SetMouseClickEnabled then p:SetMouseClickEnabled(false) end
    p:SetScript("OnEnter", function(self) setHover(self, true) end)
    p:SetScript("OnLeave", function(self)
        if MouseIsOver and MouseIsOver(self) then return end  -- (still over it: it's growing under the mouse)
        setHover(self, false)
    end)
    p.progress, p.hover = 0, false

    -- The minimized bar, at the bottom: the item (once its roll frame is gone), then the picks and
    -- the roll closest to winning.
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(BAR_H)
    p.bar = bar
    bar.itemIcon = bar:CreateTexture(nil, "ARTWORK")
    bar.itemIcon:SetSize(12, 12)
    bar.itemIcon:SetPoint("TOPLEFT", bar, "TOPLEFT", PAD, -3)
    bar.item = Skin:Text(bar, Skin.SIZE.small, "text")
    bar.item:SetJustifyH("LEFT")
    bar.item:SetWordWrap(false)
    -- Your upgrade, at the right of the item row: above the roll.
    bar.gain = Skin:Text(bar, Skin.SIZE.small, "text")
    bar.gain:SetPoint("RIGHT", bar, "TOPRIGHT", -PAD, -9)
    bar.gain:SetJustifyH("RIGHT")
    bar.gain:SetWordWrap(false)
    bar.counts = {}
    for _, kind in ipairs(BAR_KINDS) do
        local icon = bar:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ICON, ICON)
        if kind == "waiting" then icon:SetTexture(WAITING_ICON) else Party.SetChoiceIcon(icon, kind) end
        local n = Skin:StrongText(bar, Skin.SIZE.small, "text")
        n:SetPoint("LEFT", icon, "RIGHT", 2, 0)
        bar.counts[kind] = { icon = icon, n = n }
    end
    -- The roll on its own at the right end: a long name gets cut, never the roll.
    bar.leadRoll = Skin:Text(bar, Skin.SIZE.small, "text")
    bar.leadRoll:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -PAD, (BAR_H - 12) / 2)
    bar.leadRoll:SetJustifyH("RIGHT")
    bar.leadRoll:SetWordWrap(false)
    bar.lead = Skin:Text(bar, Skin.SIZE.small, "text")
    bar.lead:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -PAD, (BAR_H - 12) / 2)
    bar.lead:SetJustifyH("RIGHT")
    bar.lead:SetWordWrap(false)
    bar.leadIcon = bar:CreateTexture(nil, "ARTWORK")
    bar.leadIcon:SetSize(ICON, ICON)
    bar.leadIcon:SetPoint("RIGHT", bar.lead, "LEFT", -3, 0)

    -- The full window, above the bar: clipped to the room it has while it opens.
    local body = CreateFrame("Frame", nil, p)
    body:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    body:SetPoint("BOTTOM", bar, "TOP", 0, 0)
    if body.SetClipsChildren then body:SetClipsChildren(true) end
    body:Hide()
    p.body = body
    local inner = CreateFrame("Frame", nil, body)  -- the content, its full height from the top
    inner:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    inner:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    inner:SetHeight(1)
    p.inner = inner

    -- Header like the main window's: darker band inside the border, logo, gold GEARGUIDE.
    local header = CreateFrame("Frame", nil, inner)
    inner.header = header
    Skin:PlaceHeader(inner)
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
    for _ = 1, MAX_ROWS + 1 do addRow(p) end  -- +1: "you" (a raid's roll adds more when shown)
    placeRows(p, -HEADER_H - 4)
    p.note = Skin:Text(inner, Skin.SIZE.small, "textDim")
    p.note:SetJustifyH("LEFT")
    -- Winner view (the roll is over): a gold WINNER! with the name under it.
    p.winMark = Skin:GradientWordmark(inner, "WINNER!", 16, 1.5)
    p.winMark:SetPoint("TOP", inner, "TOP", 0, -HEADER_H - 10)
    p.youWonMark = Skin:GradientWordmark(inner, "YOU WON!", 16, 1.5)  -- when it's you
    p.youWonMark:SetPoint("TOP", inner, "TOP", 0, -HEADER_H - 10)
    p.winName = Skin:StrongText(inner, 14, "text")
    p.winName:SetPoint("TOP", p.winMark, "BOTTOM", 0, -6)
    p.winName:SetJustifyH("CENTER")
    p.winName:SetWordWrap(false)
    p.winItem = Skin:StrongText(inner, 12, "text")  -- the item, under someone else's name
    p.winItem:SetPoint("TOP", p.winName, "BOTTOM", 0, -3)
    p.winItem:SetJustifyH("CENTER")
    p.winItem:SetWordWrap(false)
    p.winSub = Skin:Text(inner, Skin.SIZE.small, "textDim")
    p.winSub:SetJustifyH("CENTER")
    return p
end

local KIND_LABEL = { need = "Need", greed = "Greed", disenchant = "Disenchant", pass = "Pass" }

-- Long item names are cut at NAME_MAX letters with "..." (never mid-letter in UTF-8). In a link only
-- the shown [name] is cut, so it still opens the item on click.
local NAME_MAX = 26
local function shortName(name)
    if #name <= NAME_MAX then return name end
    local cut = NAME_MAX
    while cut > 0 and (name:byte(cut + 1) or 0) >= 0x80 and name:byte(cut + 1) < 0xC0 do cut = cut - 1 end
    return (name:sub(1, cut):gsub("%s+$", "")) .. "..."
end
local function shortItem(r)
    if not r.link then return "[" .. shortName(r.name or "?") .. "]" end
    return (r.link:gsub("|h%[(.-)%]|h", function(n) return "|h[" .. shortName(n) .. "]|h" end, 1))
end
ns.RollShortItem = shortItem  -- for the tests

-- Need beats Greed and Disenchant (those two are equal); a roll with no pick known comes last.
local TIER = { need = 3, greed = 2, disenchant = 2 }
local rollLines  -- (below)

-- The roll is over and someone won: WINNER! (or YOU WON!), the name (or the item) and the winning
-- pick and roll; under it the top rolls. Returns the height.
local function showWinner(p, r)
    local me = short(UnitName("player"))
    p.note:Hide()
    local class = r.winnerClass
    if not class then
        if r.winner == me then class = ns:GetPlayerClass() end
        for _, m in ipairs(r.a.members or {}) do
            if short(m.name) == r.winner then class = m.class end
        end
        local who = not class and roster()[r.winner or ""]  -- a raid member
        if who then class = who.class end
    end
    local mine = r.winner == me
    -- Kept inside the window: anything still too wide is cut with "..." by the client.
    local maxW = (p:GetWidth() or PANEL_W) - 2 * (PAD + 4)
    p.winName:SetWidth(maxW)
    p.winItem:SetWidth(maxW)
    local item = shortItem(r)
    if mine then
        -- YOU WON! with the item under it (its link shows in its quality color).
        p.winName:SetText(item)
    else
        local name = r.winnerName or r.winner
        p.winName:SetText((class and ns:ClassColorHex(class) or "|cffffffff") .. name .. "|r")
        p.winItem:SetText(item)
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
    -- Under it, everyone's roll, best first (the game rolls for all once everyone has picked).
    local list = {}
    for _, l in ipairs((rollLines(r))) do
        if l[4] then list[#list + 1] = { l[1], "", l[3], l[4] } end
    end
    local function tier(l) return TIER[l[3] or ""] or 1 end
    table.sort(list, function(x, y)
        if tier(x) ~= tier(y) then return tier(x) > tier(y) end
        return x[4] > y[4]
    end)
    local shown = math.min(#list, OTHERS_MAX)
    while #p.rows < shown do addRow(p) end
    placeRows(p, -height - 6)
    for i, row in ipairs(p.rows) do fillRow(row, i <= shown and list[i] or nil) end
    if shown > 0 then height = height + 6 + shown * ROW_H end
    return height + PAD + 2
end

-- Every bar redrawn: a bar whose roll frame went gets its item name row.
local function redrawAll()
    local ids = {}
    for id in pairs(rollPanels) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do showRollPanel(id) end
end

-- Roll frames showing or hiding: the bars move (onto their own frames, or into the column). On the
-- next frame: never inside the game's (or a UI addon's) own roll frame code, and by then the frames
-- are in their places.
local function moved()
    if C_Timer and C_Timer.After then C_Timer.After(0, redrawAll) else redrawAll() end
end
local function hookRollFrame(f)
    if not f or hookedFrames[f] or not f.HookScript then return end
    hookedFrames[f] = true
    f:HookScript("OnShow", moved)
    f:HookScript("OnHide", moved)
end

-- Is this roll's own roll frame still up (you haven't picked)? Visible, not just shown: a UI addon
-- may keep the game's frames shown under a hidden parent.
local function ownFrameShown(rollID)
    local f = rollFrame(rollID)
    return f ~= nil and visible(f)
end

-- A frame's edges in UIParent's units (UI addons may scale their roll frames): left, right, top, bottom.
local function edges(f)
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (l and r and t and b) then return nil end
    local s = 1
    if f.GetEffectiveScale and UIParent.GetEffectiveScale then
        local ps = UIParent:GetEffectiveScale()
        if ps and ps > 0 then s = (f:GetEffectiveScale() or ps) / ps end
    end
    return l * s, r * s, t * s, b * s
end

-- Oldest roll first.
local function rollOrder(a, b)
    local ra, rb = rolls[a], rolls[b]
    local ta, tb = ra and ra.at or 0, rb and rb.at or 0
    if ta ~= tb then return ta < tb end
    return tostring(a) < tostring(b)
end

-- Every roll's bar where it goes: on top of its own roll frame (as wide as it, at least PANEL_W;
-- under the roll frames above it until it opens). The others (their roll frame is gone) join up
-- into one column, oldest at the bottom: on top of the topmost bar on a roll frame, or with none,
-- where the lowest one last was.
function layoutPanels()
    local attached, column = {}, {}
    for rollID, p in pairs(rollPanels) do
        local f = rollFrame(rollID)
        hookRollFrame(f)
        if f and visible(f) then attached[#attached + 1] = { p = p, f = f } else column[#column + 1] = rollID end
    end
    local top, topY, low, lowY
    for _, a in ipairs(attached) do
        local p, f = a.p, a.f
        local l, r, t = edges(f)
        if p.anchor ~= f then
            p:ClearAllPoints()
            p:SetPoint("BOTTOM", f, "TOP", 0, 2)
            p.anchor = f
        end
        p:SetWidth(math.max(l and (r - l) or f:GetWidth() or 0, PANEL_W))
        p.baseStrata, p.baseLevel = f:GetFrameStrata(), math.max((f:GetFrameLevel() or 1) - 1, 0)
        if not p.hover and (p.progress or 0) == 0 then
            p:SetFrameStrata(p.baseStrata)
            p:SetFrameLevel(p.baseLevel)
        end
        if t and (not topY or t > topY) then top, topY = p, t end
        if t and (not lowY or t < lowY) then low, lowY = p, t end
    end
    if low and low:GetLeft() and low:GetBottom() then lastSpot = { low:GetLeft(), low:GetBottom(), low:GetWidth() } end
    table.sort(column, rollOrder)
    local below = top
    for _, rollID in ipairs(column) do
        local p = rollPanels[rollID]
        p:ClearAllPoints()
        if below then
            p:SetPoint("BOTTOM", below, "TOP", 0, -1)  -- joined: one shared border line
            p:SetWidth(below:GetWidth())
        elseif lastSpot then
            p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", lastSpot[1], lastSpot[2])
            p:SetWidth(lastSpot[3])
        else
            p:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 340)
            -- As wide as a roll frame would be (the game's frames have their size even while hidden).
            p:SetWidth(math.max(GroupLootFrame1 and GroupLootFrame1:GetWidth() or 0, FREE_W))
        end
        p.anchor = below or UIParent
        p.baseStrata, p.baseLevel = "HIGH", nil
        if not p.hover and (p.progress or 0) == 0 then p:SetFrameStrata("HIGH") end
        below = p
    end
end
Party.LayoutRolls = function() layoutPanels() end  -- (tests)

local function releasePanel(rollID)
    standIns[rollID], found[rollID], scans[rollID] = nil, nil, nil
    local p = rollPanels[rollID]
    if not p then return end
    p:Hide()
    p:SetScript("OnUpdate", nil)
    p:ClearAllPoints()
    p.anchor, p.hover = nil, false
    applyProgress(p, 0)
    rollPanels[rollID] = nil
    panelPool[#panelPool + 1] = p
    layoutPanels()  -- the column closes up
end

local function dim(text) return "|cff999999" .. text .. "|r" end

-- How much of an upgrade the item is for you ("" with no gear to compare yet).
local function myGain(a)
    if not a.gear then return "" end
    if a.me and a.me > 0.05 then return ns.Skin:Hex("upgrade") .. gainText(a.me) .. "|r" end
    return dim(a.me and "no upgrade" or "can't use")
end

-- Rows: you, then everyone in the party (upgrades first), each with their pick's icon beside the
-- name, their roll and what the item is worth to them; then the top OTHERS_MAX of everyone else who
-- picked or it's an upgrade for (a raid), best pick and roll first. Returns the lines and how many more.
function rollLines(r)
    local a, Skin, me = r.a, ns.Skin, short(ns.Plain(UnitName("player")))
    local lines = {}
    local mine = myGain(a)
    lines[1] = { (r.winner and r.winner == me and WON or "") .. "You", mine, r.choices[me or ""], r.rolled[me or ""],
        won = r.winner ~= nil and r.winner == me }
    local listed = { [me or ""] = true }
    for _, m in ipairs(a.members or {}) do listed[short(m.name) or ""] = true end
    local others = {}
    local function add(key) if not listed[key] then listed[key] = true; others[#others + 1] = key end end
    for _, key in ipairs(r.order or {}) do add(key) end
    for key in pairs(r.rolled) do add(key) end
    local gains = a.gains or {}
    for key, g in pairs(gains) do if g then add(key) end end  -- an upgrade for them, picked or not
    local function rank(key)  -- Need, Greed/Disenchant, no pick known yet, Pass
        local kind = r.choices[key]
        return TIER[kind or ""] or (kind == "pass" and 0 or 1)
    end
    table.sort(others, function(x, y)
        if rank(x) ~= rank(y) then return rank(x) > rank(y) end
        if (r.rolled[x] or -1) ~= (r.rolled[y] or -1) then return (r.rolled[x] or -1) > (r.rolled[y] or -1) end
        if (gains[x] or -1) ~= (gains[y] or -1) then return (gains[x] or -1) > (gains[y] or -1) end
        return x < y
    end)
    local people = #others > 0 and roster() or {}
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
    for i = 1, math.min(#others, OTHERS_MAX) do
        local key = others[i]
        local who = people[key]
        local name = (r.names and r.names[key]) or (who and who.name) or (key:gsub("^%l", string.upper))
        local label = ((r.winner and r.winner == key) and WON or "") .. ns:ClassColorHex(who and who.class) .. name .. "|r"
        local g = gains[key]
        local value = (not a.gear and "") or (g and Skin:Hex("upgrade") .. gainText(g) .. "|r")
            or (g == false and dim("no upgrade")) or dim("not checked")
        lines[#lines + 1] = { label, value, r.choices[key], r.rolled[key], won = r.winner ~= nil and r.winner == key }
    end
    return lines, math.max(#others - OTHERS_MAX, 0)
end

-- Who's in the roll: you and the party members GearGuide knows of (as keys, like r.choices').
local function rollPeople(r)
    local list = { short(ns.Plain(UnitName("player"))) or "" }
    for _, m in ipairs(r.a.members or {}) do list[#list + 1] = short(m.name) or "" end
    return list
end

-- A key's name to show: "You", a party member's (class colored), else the key with a capital.
local function displayName(r, key)
    if key == short(ns.Plain(UnitName("player"))) then return "You" end
    for _, m in ipairs(r.a.members or {}) do
        if short(m.name) == key then return ns:ClassColorHex(m.class) .. (cleanName(m.name) or key) .. "|r" end
    end
    local who = roster()[key]  -- a raid member
    local name = (r.names and r.names[key]) or (who and who.name) or (key:gsub("^%l", string.upper))
    return who and (ns:ClassColorHex(who.class) .. name .. "|r") or name
end

-- The roll closest to winning: the highest roll among the best pick anyone rolled with.
-- Returns key, pick kind, roll (nil: no rolls yet).
function Party.Leader(r)
    local best, bestKind, bestRoll, bestTier
    for key, roll in pairs(r.rolled) do
        local kind = r.choices[key]
        local tier = TIER[kind or ""] or 1
        if not best or tier > bestTier or (tier == bestTier and (roll > bestRoll or (roll == bestRoll and key < best))) then
            best, bestKind, bestRoll, bestTier = key, kind, roll, tier
        end
    end
    return best, bestKind, bestRoll
end

local function gold(text) return ns.Skin:Hex("accent") .. text .. "|r" end

-- The minimized bar: the item (once its roll frame is gone), how many picked what (Need, Greed and
-- Pass always; Disenchant and the ones still choosing when there are any), and on the right the roll
-- closest to winning, or the winner. Returns its height.
local function fillBar(p, r)
    local bar = p.bar
    local height = BAR_H + (r.detached and ITEM_H or 0)
    bar:SetHeight(height)
    bar.item:SetShown(r.detached and true or false)
    bar.itemIcon:SetShown(r.detached and true or false)
    local gain = r.detached and myGain(r.a) or ""
    bar.gain:SetText(gain)
    bar.gain:SetShown(gain ~= "")
    if r.detached then
        bar.item:ClearAllPoints()  -- the name takes the room the gain leaves (cut if it's long)
        bar.item:SetPoint("LEFT", bar.itemIcon, "RIGHT", 4, 0)
        if gain ~= "" then bar.item:SetPoint("RIGHT", bar.gain, "LEFT", -6, 0)
        else bar.item:SetPoint("RIGHT", bar, "RIGHT", -PAD, 0) end
        bar.item:SetText(shortItem(r))
        local id = ns.LinkToId(r.item or r.link or "")
        local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
        bar.itemIcon:SetTexture(icon or 134400)
    end
    local counts = { need = 0, greed = 0, disenchant = 0, pass = 0, waiting = 0 }
    for _, kind in pairs(r.choices) do if counts[kind] then counts[kind] = counts[kind] + 1 end end
    if not r.over then
        for _, key in ipairs(rollPeople(r)) do if not r.choices[key] then counts.waiting = counts.waiting + 1 end end
    end
    local x, y = PAD, (BAR_H - ICON) / 2
    -- Every count gets room for two digits: the icons stay put as the numbers change.
    local probe = bar.counts.need.n
    probe:SetText("00")
    local numW = math.max(probe:GetStringWidth() or 0, 12)
    for _, kind in ipairs(BAR_KINDS) do
        local c = bar.counts[kind]
        local show = kind == "need" or kind == "greed" or kind == "pass" or counts[kind] > 0
        c.icon:SetShown(show)
        c.n:SetShown(show)
        if show then
            c.icon:ClearAllPoints()
            c.icon:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, y)
            c.n:SetText(tostring(counts[kind]))
            x = x + ICON + 2 + numW + 6
        end
    end
    -- Right: the winner once it's over, else the roll closest to winning.
    local text, kind, roll
    if r.over and r.winner then
        local mine = r.winner == short(ns.Plain(UnitName("player")))
        roll, kind = r.winnerRoll or r.rolled[r.winner], r.choices[r.winner]
        text = mine and gold("You won!") or (displayName(r, r.winner) .. " won")
    elseif r.over then
        text = dim(r.allPassed and "Everyone passed" or "Roll over")
    else
        local key
        key, kind, roll = Party.Leader(r)
        if key then text = displayName(r, key) end
    end
    roll = text and roll
    -- The roll at the right end; the name gets the room left (cut if it's long, never the roll).
    bar.leadRoll:SetText(roll and gold(tostring(roll)) or "")
    bar.leadRoll:SetShown(roll and true or false)
    local rollW = roll and ((bar.leadRoll:GetStringWidth() or 0) + 4) or 0
    bar.lead:ClearAllPoints()
    bar.lead:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -PAD - rollW, (BAR_H - 12) / 2)
    bar.lead:SetText(text or "")
    bar.lead:SetWidth(math.max(20, (p:GetWidth() or PANEL_W) - x - PAD - rollW - ICON - 3))
    bar.lead:SetShown(text ~= nil)
    if kind and text then Party.SetChoiceIcon(bar.leadIcon, kind) end
    bar.leadIcon:SetShown((kind and text) and true or false)
    bar.leadIcon:ClearAllPoints()  -- just left of the text, wherever its right-justified text starts
    bar.leadIcon:SetPoint("RIGHT", bar, "BOTTOMRIGHT", -PAD - rollW - math.min(bar.lead:GetStringWidth() or 0,
        bar.lead:GetWidth() or 0) - 3, BAR_H / 2)
    return height
end
Party.RollCounts = function(rollID)  -- (tests) the bar's texts: kind -> count text (shown ones), lead text, item, gain
    local p = rollPanels[rollID]
    if not p then return nil end
    local out = {}
    for kind, c in pairs(p.bar.counts) do if c.n:IsShown() then out[kind] = c.n:GetText() end end
    local bar = p.bar
    local lead = bar.lead:IsShown() and bar.lead:GetText() or nil
    if lead and bar.leadRoll:IsShown() then lead = lead .. " " .. bar.leadRoll:GetText() end
    return out, lead, bar.item:IsShown() and bar.item:GetText() or nil, bar.gain:IsShown() and bar.gain:GetText() or nil
end

function showRollPanel(rollID)
    local r = rolls[rollID]
    if not r then releasePanel(rollID) return end
    local p = rollPanels[rollID]
    if not p then
        p = table.remove(panelPool) or newRollPanel()
        rollPanels[rollID] = p
        p.progress, p.hover = 0, false
    end
    r.detached = not ownFrameShown(rollID)
    layoutPanels()  -- first: the width (the notes wrap to it)
    -- The winner shows for RESULT_SECONDS (longer while the mouse is on it), then the window goes.
    if r.over and not r.releasing then
        r.releasing = true
        local function done()
            if rolls[rollID] ~= r then return end
            local q = rollPanels[rollID]
            if q and q.hover and C_Timer and C_Timer.After then C_Timer.After(1, done) return end
            rolls[rollID] = nil
            releasePanel(rollID)
        end
        if C_Timer and C_Timer.After then C_Timer.After(RESULT_SECONDS, done) else done() end
        if rolls[rollID] ~= r then return end
    end
    local bodyH
    if r.over and r.winner then
        bodyH = showWinner(p, r)
    else
        p.winMark:Hide(); p.youWonMark:Hide(); p.winName:Hide(); p.winItem:Hide(); p.winSub:Hide()
        local lines, more = rollLines(r)
        local shown = #lines
        while #p.rows < shown do addRow(p) end
        placeRows(p, -HEADER_H - 4)
        for i, row in ipairs(p.rows) do fillRow(row, i <= shown and lines[i] or nil) end
        local notes = {}
        if more > 0 then notes[#notes + 1] = "+" .. more .. " more" end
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
            notes[#notes + 1] = "Waiting for the others to pick. The rolls come once all have."
        end
        bodyH = HEADER_H + 4 + shown * ROW_H + PAD
        if #notes > 0 then
            p.note:ClearAllPoints()
            p.note:SetPoint("TOPLEFT", p.inner, "TOPLEFT", PAD, -HEADER_H - 4 - shown * ROW_H - 1)
            p.note:SetPoint("RIGHT", p.inner, "RIGHT", -PAD, 0)
            p.note:SetText(table.concat(notes, "\n"))
            p.note:Show()
            bodyH = bodyH + math.max(p.note:GetStringHeight() or 0, #notes * 13) + 2
        else
            p.note:Hide()
        end
    end
    p.inner:SetHeight(bodyH)
    p.minH = fillBar(p, r)
    p.fullH = bodyH + p.minH
    applyProgress(p, p.progress or 0)
    p:Show()
end

-- The roll is over (CANCEL_LOOT_ROLL, or the loot history has a winner / everyone passed): the
-- bar shows the winner for RESULT_SECONDS, then goes.
function Party.EndRoll(rollID)
    local r = rolls[rollID]
    if not r then return end
    r.over = true  -- (again for news after the end, like a late winner: a redraw)
    showRollPanel(rollID)
end

Party.ShowRoll = function(rollID) showRollPanel(rollID) end  -- (dev test)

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
        if name ~= me then keepName(r, name, plainOf(info.playerName, "string")) end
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
    keepName(r, name, raw)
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
        choices = {}, order = {}, rolled = {}, at = t }
    -- The roll is over at the latest when its timer runs out (rollTime: milliseconds).
    local r = rolls[rollID]
    local secs = (tonumber(ns.Plain(rollTime)) or 60000) / 1000
    if C_Timer and C_Timer.After then
        C_Timer.After(secs + 1, function() if rolls[rollID] == r then Party.EndRoll(rollID) end end)
    end
    showRollPanel(rollID)
    -- No roll frame yet: a UI addon may build its own a little later. Looked for again then.
    if C_Timer and C_Timer.After and not ownFrameShown(rollID) then
        for _, delay in ipairs({ SCAN_GAP, 3 * SCAN_GAP }) do
            C_Timer.After(delay, function() if rolls[rollID] == r and not r.over then showRollPanel(rollID) end end)
        end
    end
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
        tip:AddLine(string.format("%d group member%s not checked yet (out of inspect range)", a.unchecked,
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
    -- Like the game: your roll window goes, GearGuide's stays until the roll is over.
    previewFrame:Hide()
    showRollPanel(PREVIEW)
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
        if r then showRollPanel(arg1) end  -- into the column: "Waiting for the others..."
    elseif event == "GROUP_ROSTER_UPDATE" then
        local keep = {}
        for _, u in ipairs(groupUnits()) do keep[guidOf(u) or ""] = true end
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
