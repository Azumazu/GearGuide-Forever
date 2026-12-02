local _, ns = ...

-- Item set bonuses ("Earthfury Raiment": (3) Set: ..., (5) Set: ..., (8) Set: ...).
--
-- Which set an item belongs to: item.set (Data.lua, from cmangos item_template.itemset; or the
-- client's GetItemInfo for items the data doesn't have). The bonuses themselves and how many pieces
-- each needs aren't in any database GearGuide may use, so they're read from item tooltips in game
-- (GearGuideLearned.sets) and releases ship what was learned (GearGuide_Data.sets).
--
-- The tooltip shows bonuses you already have as "Set: ..." (no piece count) and the others as
-- "(5) Set: ...". Bonuses are listed by piece count, so an active bonus's count is worked out from
-- the order and the number you wear; until that's certain, the number worn when it was seen is used.
--
-- Scoring: what a piece adds is the bonus it completes. With 4 other Earthfury pieces worn, a fifth
-- is worth its stats plus the (5) bonus. The piece you wear in that slot is valued the same way, so
-- swapping a set piece for something else counts the bonus it breaks.

local sets = {}  -- this file's helpers, exposed for tests as ns.Sets
ns.Sets = sets

---------------------------------------------------------------------------
-- Tooltip lines
---------------------------------------------------------------------------
-- A client format string ("(%d) Set: %s") as an anchored Lua pattern with captures.
local function toPattern(fmt, fallback)
    fmt = type(fmt) == "string" and fmt or fallback
    fmt = fmt:gsub("%%%d%$", "%%")  -- "%1$s" (some locales) -> "%s"
    local p = fmt:gsub("%%d", "\1"):gsub("%%s", "\2")
    p = p:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("\1", "(%%d+)"):gsub("\2", "(.+)")
    return "^" .. p .. "$"
end

local P  -- patterns, made on first use (the client's strings are loaded by then)
local function patterns()
    if not P then
        P = {
            name = toPattern(ITEM_SET_NAME, "%s (%d/%d)"),
            gray = toPattern(ITEM_SET_BONUS_GRAY, "(%d) Set: %s"),
            active = toPattern(ITEM_SET_BONUS, "Set: %s"),
        }
    end
    return P
end

-- Is this tooltip line the start of the set section ("Earthfury Raiment (3/8)")?
-- Returns name, worn, size.
function sets.HeaderOf(text)
    if type(text) ~= "string" then return nil end
    local name, have, size = text:match(patterns().name)
    if name then return name, tonumber(have), tonumber(size) end
end

-- One set line -> threshold (nil when active: "Set: ...") and text; nil if not a bonus line.
function sets.BonusOf(text)
    if type(text) ~= "string" then return nil end
    local p = patterns()
    local t, tx = text:match(p.gray)
    if t then return true, tonumber(t), tx end
    tx = text:match(p.active)
    if tx then return true, nil, tx end
end

-- Stats a bonus gives ("+200 Armor.", "Increases your chance to hit by 1%."); nil for effects
-- that aren't stats (procs, totem range...), which GearGuide can't put a number on.
local ALL_RES = "all resistances"
local ENGLISH = { strength = "STR", agility = "AGI", stamina = "STA", intellect = "INT", spirit = "SPI",
    ["attack power"] = "AP", ["ranged attack power"] = "RAP", defense = "DEF" }  -- if the client's names don't match
function sets.BonusStats(text)
    if type(text) ~= "string" then return nil end
    local lower = text:lower()
    local n, name = lower:match("^%+(%d+) (.-)%.?$")
    if n then
        n = tonumber(n)
        if name == ALL_RES then return { R2 = n, R3 = n, R4 = n, R5 = n, R6 = n } end
        if name == (type(RESISTANCE0_NAME) == "string" and RESISTANCE0_NAME:lower() or "armor") then
            return { ARMOR = n }
        end
        local key = (ns.TooltipStatNames and ns.TooltipStatNames()[name]) or ENGLISH[name]
        if key then return { [key] = n } end
    end
    for _, p in ipairs(ns.EQUIP_PATTERNS or {}) do
        local v = lower:match(p[1])
        if v then return { [p[2]] = tonumber(v) } end
    end
    return nil
end

---------------------------------------------------------------------------
-- Learned set records: { n = name, size = pieces, b = { { t = count, hi = max, tx = text, st = stats } } }
---------------------------------------------------------------------------
local function learnedSets()
    if type(GearGuideLearned) ~= "table" then return nil end
    GearGuideLearned.sets = GearGuideLearned.sets or {}
    return GearGuideLearned.sets
end

local function shippedSet(id)
    return GearGuide_Data and GearGuide_Data.sets and GearGuide_Data.sets[id]
end

function ns:GetSet(id)
    local l = learnedSets()
    return (l and l[id]) or shippedSet(id)
end

-- The piece count a bonus needs: known, else the most it can be.
function sets.Threshold(b)
    return b.t or b.hi
end

-- Fills in counts the order pins down: bonus i needs more pieces than bonus i-1 and fewer than
-- bonus i+1, and an active bonus at most what was worn when it was seen.
function sets.Resolve(rec)
    local b, prev = rec.b, 1
    for i = 1, #b do
        local e = b[i]
        if not e.t then
            local min, max = prev + 1, e.hi or rec.size or 99
            for j = i + 1, #b do
                if b[j].t then max = math.min(max, b[j].t - (j - i)) break end
            end
            if min >= max then e.t, e.hi = min, nil end
        end
        prev = e.t or (prev + 1)
    end
end

local function sameTexts(a, obs)
    if not (a and a.b and #a.b == #obs) then return false end
    for i, o in ipairs(obs) do
        if a.b[i].tx ~= o.tx then return false end
    end
    return true
end

local function signature(rec)
    local parts = {}
    for i, e in ipairs(rec.b) do parts[i] = tostring(e.t) .. "/" .. tostring(e.hi) end
    return table.concat(parts, ",")
end

-- lines: the tooltip's text lines in order. Returns true if anything new was learned.
function ns:LearnSetTooltip(setId, lines)
    setId = tonumber(setId)
    local store = learnedSets()
    if not (setId and setId > 0 and store and type(lines) == "table") then return false end
    local name, have, size
    local obs = {}
    for _, text in ipairs(lines) do
        if not name then
            name, have, size = sets.HeaderOf(text)
        else
            local isBonus, t, tx = sets.BonusOf(text)
            if isBonus then obs[#obs + 1] = { t = t, tx = tx } end
        end
    end
    if not name or #obs == 0 then return false end

    local rec = store[setId]
    local before = rec and signature(rec) or ""
    if not sameTexts(rec, obs) then
        -- New (or the bonuses changed with a patch): start from what the release knew, if it matches.
        local base = shippedSet(setId)
        rec = { n = name, size = size, b = {} }
        for i, o in ipairs(obs) do
            local s = sameTexts(base, obs) and base.b[i] or nil
            rec.b[i] = { tx = o.tx, t = s and s.t, hi = s and s.hi }
        end
        store[setId] = rec
        before = ""
    end
    rec.n, rec.size = name, size
    for i, o in ipairs(obs) do
        local e = rec.b[i]
        e.st = sets.BonusStats(o.tx)
        if o.t then
            e.t, e.hi = o.t, nil
        elseif not e.t then
            e.hi = math.min(e.hi or have, have)
        end
    end
    sets.Resolve(rec)
    if signature(rec) ~= before then
        if self.RequestRefresh then self:RequestRefresh() end
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- Which set an item is in
---------------------------------------------------------------------------
local setOfId = {}
function ns:ItemSetId(id, item)
    if item and item.set then return item.set end
    if not id then return nil end
    local d = GearGuide_Data and GearGuide_Data.items and GearGuide_Data.items[id]
    if d and d.set then return d.set end
    local c = setOfId[id]
    if c ~= nil then return c or nil end
    local name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, setId = ns.GetItemInfo(id)
    if not name then return nil end  -- not loaded yet: ask again later
    setOfId[id] = (tonumber(setId) or 0) > 0 and setId or false
    return setOfId[id] or nil
end

-- Older records (a scan from before sets were read) get the set ID the shipped data has.
function ns:FillItemSets()
    for _, layer in ipairs({ GearGuideHarvest and GearGuideHarvest.items, GearGuideLearned and GearGuideLearned.items }) do
        for id, rec in pairs(layer or {}) do
            if type(rec) == "table" and not rec.set then
                local d = GearGuide_Data.items[id]
                if d and d.set then rec.set = d.set end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Pieces worn
---------------------------------------------------------------------------
local INV_LAST = 18  -- head to ranged (19 is the tabard)

-- { [set id] = { n = pieces, slots = { [inventory slot] = true } } } for { [slot] = link }.
function ns:SetCounts(links)
    local out = {}
    for slot, link in pairs(links or {}) do
        local id = link and ns.LinkToId(link)
        local sid = id and self:ItemSetId(id)
        if sid then
            local w = out[sid]
            if not w then w = { n = 0, slots = {} }; out[sid] = w end
            w.n = w.n + 1
            w.slots[slot] = true
        end
    end
    return out
end

local worn  -- the player's, until the gear changes
function ns:WornSets()
    if worn then return worn end
    local links = {}
    for slot = 1, INV_LAST do
        if slot ~= 4 then links[slot] = GetInventoryItemLink("player", slot) end  -- 4: shirt
    end
    worn = self:SetCounts(links)
    return worn
end
function ns:InvalidateWornSets() worn = nil end

---------------------------------------------------------------------------
-- Value
---------------------------------------------------------------------------
local groupSlots = {}  -- equip location -> { [inventory slot] = true }
local function slotsOf(eq)
    local s = groupSlots[eq]
    if s == nil then
        local g = ns.EQUIPLOC_GROUP[eq] and ns.SLOT_GROUP_BY_KEY[ns.EQUIPLOC_GROUP[eq]]
        s = false
        if g then
            s = {}
            for _, slot in ipairs(g.inv) do s[slot] = true end
        end
        groupSlots[eq] = s
    end
    return s or nil
end

-- The set bonus an item completes and how many pieces that makes, given what's worn
-- (wornSets from SetCounts / WornSets). Returns bonuses (list), pieces, set record; nil if none.
function ns:SetBonusesCompleted(item, wornSets)
    local sid = item and item.set
    if not (sid and wornSets) then return nil end
    local rec = self:GetSet(sid)
    if not (rec and rec.b) then return nil end
    local mine = wornSets[sid]
    local others = mine and mine.n or 0
    if mine then
        local own = slotsOf(item.eq)
        for slot in pairs(mine.slots) do
            if own and own[slot] then others = others - 1 end  -- the piece in this slot is the one replaced
        end
    end
    local pieces, out = others + 1, nil
    for _, b in ipairs(rec.b) do
        if sets.Threshold(b) == pieces then
            out = out or {}
            out[#out + 1] = b
        end
    end
    return out, pieces, rec
end

-- Score the completed bonus adds, with the weights ScoreItem uses (ns.ScoringWeights).
function ns:SetBonusValue(item, weights, ctx)
    local done = ctx and ctx.wornSets and self:SetBonusesCompleted(item, ctx.wornSets)
    if not done then return 0 end
    local v = 0
    for _, b in ipairs(done) do
        for k, n in pairs(b.st or {}) do v = v + n * (weights[k] or 0) end
    end
    return v
end

-- Stats of every bonus active for a set of links ({ [slot] = link }): the build simulator.
function ns:SetBonusStatsFor(links)
    local out = {}
    for sid, w in pairs(self:SetCounts(links)) do
        local rec = self:GetSet(sid)
        for _, b in ipairs(rec and rec.b or {}) do
            local t = sets.Threshold(b)
            if t and t <= w.n then
                for k, n in pairs(b.st or {}) do out[k] = (out[k] or 0) + n end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Reading set tooltips in game
---------------------------------------------------------------------------
local function tooltipLines(link)
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local out = {}
            for i, line in ipairs(data.lines) do out[i] = ns.Plain(line.leftText) or "" end
            return out
        end
    end
    return nil
end

-- Reads the set section of an item's tooltip. Called for worn pieces whenever the gear changes, and
-- for set items you look at, so counts get pinned down as you wear more or fewer pieces.
-- true: learned something; false: nothing new; nil: the tooltip isn't loaded yet.
local readThisGear = {}  -- set id -> pieces worn when last read
function ns:ReadSetFromLink(link, setId)
    setId = setId or self:ItemSetId(ns.LinkToId(link))
    if not setId then return false end
    local lines = tooltipLines(link)
    if not (lines and lines[2]) then return nil end  -- not loaded yet
    return self:LearnSetTooltip(setId, lines)
end

local function unresolved(rec)
    if not rec then return true end
    for _, b in ipairs(rec.b or {}) do
        if not b.t then return true end
    end
    return false
end

-- A set item's tooltip is worth reading when its set isn't fully known and this many worn pieces
-- hasn't been read yet this session.
function ns:MaybeReadSet(link)
    local id = link and ns.LinkToId(link)
    local sid = id and self:ItemSetId(id)
    if not sid or not unresolved(self:GetSet(sid)) then return end
    local n = (self:WornSets()[sid] or {}).n or 0
    if readThisGear[sid] == n then return end
    if self:ReadSetFromLink(link, sid) ~= nil then readThisGear[sid] = n end
end

local function readWorn()
    for slot = 1, INV_LAST do
        local link = slot ~= 4 and GetInventoryItemLink("player", slot)
        if link then ns:MaybeReadSet(link) end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
local pendingRead
ev:SetScript("OnEvent", function(_, event)
    worn = nil
    if event == "PLAYER_LOGIN" and ns.FillItemSets then
        pcall(ns.FillItemSets, ns)
    end
    if not pendingRead and C_Timer then  -- after the burst of events a gear swap fires
        pendingRead = true
        C_Timer.After(event == "PLAYER_LOGIN" and 6 or 1, function()
            pendingRead = false
            readWorn()
        end)
    end
end)
