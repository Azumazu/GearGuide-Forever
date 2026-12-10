local _, ns = ...

---------------------------------------------------------------------------
-- Enchants and other permanent enhancements (armor kits, scopes, Arcanums...): the data and what
-- each one gives.
--
-- GearGuide_Data.enchants[enchant id] (GearGuideTools/enchants.py, from the cmangos dump): name,
-- spell, which items it fits (ic item class, sm subclass mask, im inventory type mask), how you
-- get it (tr trainer, f Formula items, i items that apply it), sk Enchanting skill, r reagents, and
-- t: its text ("+7 Agility").
--
-- The text isn't in any database GearGuide may use: the game shows it on an enchanted item's
-- tooltip. GearGuide asks the client for the tooltip of a plain item and of the same item with the
-- enchant ("item:id:enchant"); the line only the second one has is the enchant's text. Texts are
-- kept in GearGuideLearned.enchants and releases ship them. Enchants seen on gear that the data
-- doesn't know (WoW: Forever's own) are read the same way and kept with the slot they were on.
--
-- Procs (Crusader, Fiery Weapon...): p = proc spell, procs per minute, its stat buff or damage
-- (cmangos). How long a buff lasts is read in game too, from the proc spell's tooltip (d).
--
-- Public: ns:GetEnchant(id) -> record, text; ns:EnchantIds(); ns.EnchantFits(e, item);
--         ns.LinkEnchant(link); ns:ReadEnchantText(id, hostId); ns:EnchantStats(id) -> stats, full;
--         ns.ParseEnchantText(text) -> stats, full; ns:EnchantProcDuration(id);
--         ns:EnchantAverageStats(id, item); ns:EnchantValue(id, item, weights) -> value, stats;
--         ns:EnchantsFor(item, weights, opts) -> best first; ns:EnchantHow(id)
---------------------------------------------------------------------------
local Plain = ns.Plain
local READ_PER_TICK = 20
local FALLBACK_HOST = 6948  -- Hearthstone: every character has it cached

local function shipped() return GearGuide_Data and GearGuide_Data.enchants or {} end
local function learned()
    if not GearGuideLearned then return {} end
    GearGuideLearned.enchants = type(GearGuideLearned.enchants) == "table" and GearGuideLearned.enchants or {}
    return GearGuideLearned.enchants
end

-- Record (shipped, or a learned-only one) and its text (read in game, else shipped).
function ns:GetEnchant(id)
    local e, l = shipped()[id], learned()[id]
    local text = (type(l) == "table" and l.t) or (e and e.t) or nil
    return e or (type(l) == "table" and l) or nil, text
end

-- How long the enchant's proc buff lasts (seconds), or nil while not read.
function ns:EnchantProcDuration(id)
    local e, l = shipped()[id], learned()[id]
    return (type(l) == "table" and l.d) or (e and e.d) or nil
end

local idsCache  -- dropped when a new enchant is learned
function ns:EnchantIds()
    if idsCache then return idsCache end
    local out, seen = {}, {}
    for id in pairs(shipped()) do out[#out + 1], seen[id] = id, true end
    for id in pairs(learned()) do if not seen[id] then out[#out + 1] = id end end
    table.sort(out)
    idsCache = out
    return out
end

-- Something changed what enchants give (a text read, a duration): suggestions are worked out again.
local changedListeners = {}
function ns:OnEnchantsChanged(fn) changedListeners[#changedListeners + 1] = fn end
local changePending = false
local function enchantsChanged()
    idsCache = nil
    if ns.InvalidateEnchantAdvice then ns.InvalidateEnchantAdvice() end
    if changePending then return end
    changePending = true
    local function fire()
        changePending = false
        for _, fn in ipairs(changedListeners) do pcall(fn) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.5, fire) else fire() end
end

---------------------------------------------------------------------------
-- Which items an enchant fits
---------------------------------------------------------------------------
local INVTYPE_INDEX = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12, INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14,
    INVTYPE_RANGED = 15, INVTYPE_CLOAK = 16, INVTYPE_2HWEAPON = 17, INVTYPE_ROBE = 20,
    INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23,
    INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26,
}
ns.INVTYPE_INDEX = INVTYPE_INDEX

local function hasBit(mask, n)
    return n ~= nil and n >= 0 and math.floor(mask / 2 ^ n) % 2 == 1
end

-- e: an enchant record; item: a GearGuide item record (c class, sc subclass, eq equip slot).
function ns.EnchantFits(e, item)
    if type(e) ~= "table" or type(item) ~= "table" then return false end
    if e.ic and item.c ~= e.ic then return false end
    if e.sm and not hasBit(e.sm, item.sc) then return false end
    if e.im and not hasBit(e.im, INVTYPE_INDEX[item.eq]) then return false end
    if not (e.ic or e.sm or e.im) and e.eq then return e.eq == item.eq end  -- learned-only: its slot
    return true
end

-- The enchant on an item link (2nd field: item:id:enchant:...), or nil.
function ns.LinkEnchant(link)
    link = Plain(link)
    if type(link) ~= "string" then return nil end
    local e = tonumber(link:match("item:%-?%d+:(%d+)"))
    return (e and e > 0) and e or nil
end

---------------------------------------------------------------------------
-- What an enchant gives: parsing its text
---------------------------------------------------------------------------
local ALL_STATS = { "STR", "AGI", "STA", "INT", "SPI" }
local ALL_RES = { "R2", "R3", "R4", "R5", "R6" }
-- English names the client's stat names don't cover (enchant texts use their own wording).
local NAMES = {
    strength = "STR", agility = "AGI", stamina = "STA", intellect = "INT", spirit = "SPI",
    health = "HEALTH", mana = "MANA", armor = "ARMOR", defense = "DEF", ["defense skill"] = "DEF",
    damage = "WDMG", ["weapon damage"] = "WDMG",
    ["attack power"] = "AP", ["ranged attack power"] = "RAP",
    ["spell damage and healing"] = "SP", ["healing and spell damage"] = "SP", ["spell damage"] = "SP",
    ["spell power"] = "SP", ["damage and healing spells"] = "SP",
    ["healing spells"] = "HEAL", ["healing"] = "HEAL", ["healing power"] = "HEAL",
    stats = "ALL", ["all stats"] = "ALL", ["all resistances"] = "RES",
    hit = "HIT", ["critical strike"] = "CRIT", crit = "CRIT", dodge = "DODGE", parry = "PARRY",
    block = "BLOCK", haste = "HASTE", ["spell hit"] = "SHIT", ["spell critical strike"] = "SCRIT",
    ["fire resistance"] = "R2", ["nature resistance"] = "R3", ["frost resistance"] = "R4",
    ["shadow resistance"] = "R5", ["arcane resistance"] = "R6",
}
local MP5_PATTERNS = { "(%d+) mana every 5 sec", "(%d+) mana per 5 sec", "mana regen (%d+) per 5 sec",
    "(%d+) mana regen" }

local function add(out, key, n)
    if key == "ALL" then
        for _, k in ipairs(ALL_STATS) do out[k] = (out[k] or 0) + n end
    elseif key == "RES" then
        for _, k in ipairs(ALL_RES) do out[k] = (out[k] or 0) + n end
    else
        out[key] = (out[key] or 0) + n
    end
end

-- Hit, crit, dodge... are rating points in GearGuide's stats (items list ratings); a text that says
-- "+1% Hit" is turned into the rating that gives 1%.
local function percentAsRating(key, n)
    local per = ns.RatingPct and ns.RatingPct(key, 60)
    return per and n / per or n
end

-- "+7 Agility" -> { AGI = 7 }, true. Several parts ("+24 Ranged Attack Power/+10 Stamina/+1% Hit",
-- "Reinforced (+24 Armor)") add up. full: every "+N something" part was understood. nil: the text
-- has no numbers to read (a proc like "Crusader", "Minor Speed Increase"). Kept per text: callers
-- don't change the table.
local parseText
local parsed = {}
function ns.ParseEnchantText(text)
    if type(text) ~= "string" or text == "" then return nil end
    local hit = parsed[text]
    if not hit then
        local stats, full = parseText(text)
        hit = { stats or false, full }
        parsed[text] = hit
    end
    return hit[1] or nil, hit[2]
end

function parseText(text)
    local lower = text:lower()
    local out, parts, known = {}, 0, 0
    for _, p in ipairs(MP5_PATTERNS) do
        local n = lower:match(p)
        if n then
            add(out, "MP5", tonumber(n)); parts, known = parts + 1, known + 1
            lower = lower:gsub(p, "")
            break
        end
    end
    local names = ns.TooltipStatNames and ns.TooltipStatNames() or {}
    local function part(n, pct, name)
        name = name:gsub("%s+and%s*$", ""):match("^%s*(.-)%s*$")
        parts = parts + 1
        local key = (pct == "" and names[name]) or NAMES[name]
        if key then
            known = known + 1
            add(out, key, pct ~= "" and percentAsRating(key, tonumber(n)) or tonumber(n))
        end
    end
    local forward = parts
    for n, pct, name in lower:gmatch("%+(%d+)(%%?) ([%a' ]+)") do part(n, pct, name) end  -- "+7 Agility"
    if parts == forward then
        for name, n, pct in lower:gmatch("([%a' ]+) %+(%d+)(%%?)") do part(n, pct, name) end  -- "Spell Damage +30"
    end
    if parts == 0 then  -- worded like an item's equip line ("Increases your chance to hit by 1%.")
        for _, p in ipairs(ns.EQUIP_PATTERNS or {}) do
            local v = lower:match(p[1])
            if v then
                v = tonumber(v)
                add(out, p[2], p[1]:find("%%%%") and percentAsRating(p[2], v) or v)  -- "by 1%": a percent
                return out, true
            end
        end
        return nil
    end
    return out, known == parts
end

-- Stats of an enchant (nil: no text read yet, or not stats), and whether every part was understood.
function ns:EnchantStats(id)
    local _, text = self:GetEnchant(id)
    return ns.ParseEnchantText(text)
end

---------------------------------------------------------------------------
-- Reading texts in game
---------------------------------------------------------------------------
local function tooltipLines(link)
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not (ok and type(data) == "table" and type(data.lines) == "table" and data.lines[2]) then return nil end
    local out = {}
    for i, line in ipairs(data.lines) do out[i] = Plain(line.leftText) or "" end
    return out
end

local enchantedPattern
local function stripEnchanted(text)
    if not enchantedPattern then  -- "Enchanted: %s" (newer clients put it before the text)
        local fmt = type(ENCHANTED_TOOLTIP_LINE) == "string" and ENCHANTED_TOOLTIP_LINE or "Enchanted: %s"
        enchantedPattern = "^" .. fmt:gsub("%%%d?%$?s", "\1"):gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            :gsub("\1", "(.+)") .. "$"
    end
    return text:match(enchantedPattern) or text
end

-- A cached item to show enchants on: something you wear, else the Hearthstone.
local function host()
    for slot = 1, 18 do
        local id = GetInventoryItemID and Plain(GetInventoryItemID("player", slot))
        if id then return id end
    end
    return FALLBACK_HOST
end

-- Reads the enchant's text. true: read (and kept); false: the client shows nothing for it; nil:
-- the tooltip isn't loaded yet (try again later). hostId/eq: the item it was seen on (gear).
function ns:ReadEnchantText(id, hostId, eq)
    hostId = hostId or host()
    local base, with = tooltipLines("item:" .. hostId), tooltipLines("item:" .. hostId .. ":" .. id)
    if not (base and with) then return nil end
    local count = {}
    for _, l in ipairs(base) do count[l] = (count[l] or 0) + 1 end
    local text
    for _, l in ipairs(with) do
        if (count[l] or 0) > 0 then count[l] = count[l] - 1
        elseif l ~= "" then text = stripEnchanted(l) break end
    end
    if not text then return false end
    local l = learned()
    local rec = type(l[id]) == "table" and l[id] or {}  -- read again: keep its slot and proc duration
    local changed = rec.t ~= text
    rec.t = text
    if eq and not shipped()[id] then rec.eq = eq end
    l[id] = rec
    if changed then enchantsChanged() end
    return true
end

-- How long a proc's buff lasts ("Increases Strength by 100 for 15 sec."): the proc spell's tooltip,
-- else the enchant spell's ("...increases Strength by 100 for 15 sec."). true: read; false: no
-- duration shown; nil: not loaded yet.
function ns:ReadProcDuration(id)
    local e = shipped()[id]
    if not (e and e.p) then return false end
    local loaded = false
    for _, sid in ipairs({ e.p.s or 0, e.s or 0 }) do
        local lines = sid > 0 and tooltipLines("spell:" .. sid)
        if lines then
            loaded = true
            for _, line in ipairs(lines) do
                local n, unit = line:lower():match("for (%d+%.?%d*) (%a+)")
                n = tonumber(n)
                local d = n and ((unit:find("^min") and n * 60) or (unit:find("^sec") and n)) or nil
                if d and d > 0 then
                    local l = learned()
                    local rec = type(l[id]) == "table" and l[id] or {}
                    local changed = rec.d ~= d
                    rec.d = d
                    l[id] = rec
                    if changed then enchantsChanged() end
                    return true
                end
            end
        end
    end
    if loaded then return false end
    return nil
end

-- Reads every enchant whose text isn't known yet, READ_PER_TICK at a time. done(read, missing).
local reading = false
function ns:ReadAllEnchantTexts(force, done)
    if reading then return false end
    reading = true
    local ids, i, read, missing = {}, 1, 0, 0
    for _, id in ipairs(self:EnchantIds()) do
        local _, text = self:GetEnchant(id)
        if force or not text then ids[#ids + 1] = id end
    end
    for _, id in ipairs(self:EnchantIds()) do  -- a handful: buff procs (Crusader)
        local e = shipped()[id]
        if e and e.p and e.p.st and (force or not self:EnchantProcDuration(id)) then pcall(self.ReadProcDuration, self, id) end
    end
    local hostId = host()
    local function step()
        for _ = 1, READ_PER_TICK do
            local id = ids[i]
            if not id then
                reading = false
                if done then done(read, missing) end
                return
            end
            i = i + 1
            local ok = self:ReadEnchantText(id, hostId)
            if ok then read = read + 1 else missing = missing + 1 end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.1, step) else step() end
    end
    step()
    return true
end

-- Enchants on your gear that the data doesn't know yet (or whose text isn't read).
local function readWorn()
    for slot = 1, 18 do
        local link = GetInventoryItemLink and Plain(GetInventoryItemLink("player", slot))
        local eid = ns.LinkEnchant(link)
        if eid and not select(2, ns:GetEnchant(eid)) then
            local _, _, _, _, _, _, _, _, eq = ns.GetItemInfo(link)
            ns:ReadEnchantText(eid, ns.LinkToId(link), eq)
        end
    end
end

---------------------------------------------------------------------------
-- What an enchant is worth: its stats, procs averaged over a fight, scored with the spec's weights
---------------------------------------------------------------------------
local PROC_HITS = 1.4         -- special attacks can proc too: about 40% more procs than white hits alone
local AP_PER_DPS = 14         -- 14 attack power = 1 damage per second
local HEALTH_PER_STA, MANA_PER_INT = 10, 15
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- GearGuide's data has no weapon speeds: a typical one per kind of weapon, for "+N Damage" per hit.
local function weaponSpeed(item)
    if item.c == 2 and item.sc == 15 then return 1.8 end  -- daggers
    if item.eq == "INVTYPE_2HWEAPON" then return 3.4 end
    if item.eq == "INVTYPE_THROWN" then return 2.0 end
    if RANGED[item.eq] then return 2.9 end
    return 2.6
end
ns.EnchantWeaponSpeed = weaponSpeed  -- (tests)

-- The enchant's stats on this item, in GearGuide's stat keys: health and mana as Stamina and
-- Intellect, "+N Damage" as weapon DPS, procs as their average (a buff's stats times how much of the
-- time it's up, damage as attack power).
function ns:EnchantAverageStats(id, item)
    item = type(item) == "table" and item or {}
    local e, text = self:GetEnchant(id)
    local out = {}
    local function add(k, v) out[k] = (out[k] or 0) + v end
    for k, v in pairs(ns.ParseEnchantText(text) or {}) do
        if k == "HEALTH" then add("STA", v / HEALTH_PER_STA)
        elseif k == "MANA" then add("INT", v / MANA_PER_INT)
        elseif k == "WDMG" then add(RANGED[item.eq] and "RDPS" or "DPS", v / weaponSpeed(item))
        else add(k, v) end
    end
    local p = e and e.p
    if p and p.ppm and not p.vs then  -- (vs: only against some creatures, like Demonslaying)
        local perSec = p.ppm * PROC_HITS / 60
        local d = self:EnchantProcDuration(id)
        if p.st and d then
            local uptime = 1 - math.exp(-perSec * d)  -- a new proc refreshes the buff
            for k, v in pairs(p.st) do add(k, v * uptime) end
        end
        if p.dmg then add("AP", p.dmg * perSec * AP_PER_DPS) end
    end
    return out
end

-- ctx (ns:GetScoringContext's): weights per rating point, like items are scored (ns.ScoringWeights).
function ns:EnchantValue(id, item, weights, ctx)
    local stats, v = self:EnchantAverageStats(id, item), 0
    local w = weights or {}
    if ctx and ns.ScoringWeights then w = ns.ScoringWeights(type(item) == "table" and item or {}, w, ctx) end
    for k, n in pairs(stats) do v = v + n * (w[k] or 0) end
    return v, stats
end

-- How to get it: { trainer = skill or nil, formulas = { item ids }, items = { item ids }, seen = true
-- (only seen on gear: WoW: Forever's own) }.
function ns:EnchantHow(id)
    local e = shipped()[id]
    if not e then return { seen = true } end
    return { trainer = e.tr and (e.sk or 1) or nil, formulas = e.f or {}, items = e.i or {} }
end

-- An enchanter can put trainer and Formula enchants on anything; enhancement items (kits, Arcanums)
-- have a level to use them.
local function usableAt(e, level)
    if e.tr or e.f or not e.i or not level then return true end
    for _, iid in ipairs(e.i) do
        local it = ns:GetItem(iid)
        if not (it and it.rl and it.rl > level) then return true end
    end
    return false
end

-- Enchants that fit an item and are worth something for the weights, best first:
-- { { id =, value =, stats =, e = record, text = } }. ctx: the scoring context (its level leaves
-- out enhancement items you can't use yet).
function ns:EnchantsFor(item, weights, ctx)
    local out = {}
    if type(item) ~= "table" then return out end
    local level = ctx and ctx.level
    for _, id in ipairs(self:EnchantIds()) do
        local e, text = self:GetEnchant(id)
        if e and ns.EnchantFits(e, item) and usableAt(e, level) then
            local v, stats = self:EnchantValue(id, item, weights, ctx)
            if v > 0 then out[#out + 1] = { id = id, value = v, stats = stats, e = e, text = text } end
        end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    return out
end

-- "Bracer - Deflection" for "Enchant Bracer - Deflection"; the text for enchants only seen on gear.
function ns:EnchantName(id)
    local e, text = self:GetEnchant(id)
    local n = e and e.n
    if n then return (n:gsub("^Enchant%s+", "")) end
    return text or ("#" .. id)
end

---------------------------------------------------------------------------
-- Advice for a piece of gear: what's on it, the best enchant, the gain. The Recommended tab, the
-- Build Simulator, tooltips and the missing-enchant marks all ask this.
---------------------------------------------------------------------------
local WEAK = 0.25  -- "weak": the best enchant is worth over a quarter more than the one on it
local GOLD = { 1, 0.82, 0 }
local SLOT_LABELS = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
    "Finger", "Finger", "Trinket", "Trinket", "Back", "Main Hand", "Off Hand", "Ranged" }
ns.ENCHANT_SLOT_LABELS = SLOT_LABELS

-- A record to fit enchants to: GearGuide's item, else what the client says about it.
function ns:ItemForEnchants(link)
    local id = ns.LinkToId(link)
    if not id then return nil end
    local item = self:GetItem(id)
    if item and item.eq then return item end
    local _, _, _, _, _, _, _, _, eq, _, _, c, sc = ns.GetItemInfo(link)
    if eq and eq ~= "" then return { eq = eq, c = c, sc = sc } end
    return nil
end

local adviceCache, adviceKey = {}, nil  -- link -> advice or false, for the player's own weights
local bestForCache = {}
function ns.InvalidateEnchantAdvice()
    adviceCache, adviceKey, bestForCache = {}, nil, {}
end

-- What the player's suggestions depend on: spec, level, custom weights.
local function contextKey(ctx)
    local key = tostring(ctx.class) .. "|" .. tostring(ctx.spec) .. "|" .. tostring(ctx.level)
    if ctx.custom and GearGuideCharDB and GearGuideCharDB.custom then
        local w = {}
        for k, v in pairs(GearGuideCharDB.custom.weights or {}) do w[#w + 1] = k .. "=" .. v end
        table.sort(w)
        key = key .. "|" .. table.concat(w, ",")
    end
    return key
end

-- { item, current = enchant id or nil, currentValue, best = entry (ns:EnchantsFor's), gain, state,
-- list } or nil when no known enchant helps the item. state: "none" (not enchanted), "weak" (the best
-- is clearly better), "ok", "unknown" (its enchant's text isn't read yet). Without weights: the
-- player's (cached per link).
function ns:EnchantAdvice(link, weights, ctx)
    link = Plain(link)
    if type(link) ~= "string" then return nil end
    local own = weights == nil
    if own then
        weights, ctx = self:GetScoringContext()
        local key = contextKey(ctx)
        if key ~= adviceKey then adviceCache, adviceKey = {}, key end
        local hit = adviceCache[link]
        if hit ~= nil then return hit or nil end
    end
    local advice
    local item = self:ItemForEnchants(link)
    local list = item and self:EnchantsFor(item, weights, ctx) or {}
    local best = list[1]
    if best then
        local cur = ns.LinkEnchant(link)
        local curValue = cur and (self:EnchantValue(cur, item, weights, ctx)) or 0
        local gain = best.value - curValue
        local state
        if not cur then state = "none"
        elseif not select(2, self:GetEnchant(cur)) and not (shipped()[cur] and shipped()[cur].p) then state = "unknown"
        elseif gain > best.value * WEAK then state = "weak"
        else state = "ok" end
        advice = { item = item, current = cur, currentValue = curValue, best = best, gain = gain, state = state,
            list = list }
    end
    if own then adviceCache[link] = advice or false end
    return advice
end

-- Gear you wear whose enchant could be better (none, or clearly weaker than the best):
-- { { slot, label, link, advice } }, the total gain.
function ns:EnchantTodo()
    local out, total = {}, 0
    for slot = 1, 18 do
        local link = slot ~= 4 and GetInventoryItemLink and Plain(GetInventoryItemLink("player", slot)) or nil
        local a = link and self:EnchantAdvice(link)
        if a and (a.state == "none" or a.state == "weak") then
            out[#out + 1] = { slot = slot, label = SLOT_LABELS[slot], link = link, advice = a }
            total = total + a.gain
        end
    end
    return out, total
end

local function itemName(iid)
    local it = ns:GetItem(iid)
    return (it and it.n) or ns.GetItemInfo(iid) or ("Item " .. iid)
end

-- The easiest way to get it, short: "Trainer (Enchanting 220)", where the kit or the Formula is.
function ns:EnchantSourceText(id)
    local how = self:EnchantHow(id)
    if how.seen then return "Seen on gear" end
    if how.trainer then return string.format("Trainer (Enchanting %d)", how.trainer) end
    if how.items[1] then return self:SourceSummary(how.items[1]) end
    if how.formulas[1] then return "Formula: " .. self:SourceSummary(how.formulas[1]) end
    return ""
end

-- The item to look at for getting it: a kit or Arcanum, else the Formula (nil: trainer only).
function ns:EnchantSourceItem(id)
    local how = self:EnchantHow(id)
    return (how.items and how.items[1]) or (how.formulas and how.formulas[1]) or nil
end

-- Your Enchanting skill, or nil.
function ns:PlayerEnchantingSkill()
    if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
    local name = "Enchanting"
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, 7411)  -- the profession's spell: its name in the client's language
        if ok and type(Plain(n)) == "string" then name = Plain(n) end
    end
    for i = 1, Plain(GetNumSkillLines()) or 0 do
        local n, header, _, rank = GetSkillLineInfo(i)
        n, rank = Plain(n), Plain(rank)
        if not Plain(header) and (n == name or n == "Enchanting") then return rank end
    end
    return nil
end

-- "4 Large Brilliant Shard, 2 Righteous Orb" (enchants an enchanter makes), or nil.
function ns:EnchantReagentsText(id)
    local e = shipped()[id]
    if not (e and e.r and e.r[1]) then return nil end
    local parts = {}
    for i = 1, #e.r - 1, 2 do parts[#parts + 1] = e.r[i + 1] .. " " .. itemName(e.r[i]) end
    return table.concat(parts, ", ")
end

-- What an enchant costs at the auction house, from the prices you've seen there: its kit or Arcanum
-- (the cheapest one), or the reagents an enchanter needs, added up. Returns copper (nil: no price
-- seen), how many reagents have no price yet, and "kit" or "reagents".
function ns:EnchantCost(id)
    local e = shipped()[id]
    if not (e and self.AuctionPrice) then return nil end
    if e.i and e.i[1] then
        local best
        for _, iid in ipairs(e.i) do
            local p = self:AuctionPrice(iid)
            if p and (not best or p < best) then best = p end
        end
        return best, 0, "kit"
    end
    if not (e.r and e.r[1]) then return nil end
    local total, missing, priced = 0, 0, false
    for i = 1, #e.r - 1, 2 do
        local p = self:AuctionPrice(e.r[i])
        if p then total, priced = total + p * e.r[i + 1], true else missing = missing + 1 end
    end
    return priced and total or nil, missing, "reagents"
end

-- "About 1g 20s at the auction house (2 reagents without a price yet)", or nil.
function ns:EnchantCostText(id)
    local cost, missing, kind = self:EnchantCost(id)
    if not cost then return nil end
    local text = "About " .. ns.CoinText(cost) .. " at the auction house"
    if kind == "reagents" and missing > 0 then
        text = text .. string.format(" (%d reagent%s without a price yet)", missing, missing == 1 and "" or "s")
    end
    return text
end

-- How to get an enchant, for tooltips: trainers, Formulas and kits with their sources (and their
-- auction house price), whether an enchanter has to make it, the reagents and what they cost.
function ns:AddEnchantHowLines(tip, id)
    local WHITE, DIM = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }
    local function line(text, c) tip:AddLine(text, c[1], c[2], c[3], true) end
    local function itemLine(iid)
        local ah = self.AuctionPriceText and self:AuctionPriceText(iid)
        line(itemName(iid) .. ": " .. self:SourceSummary(iid) .. (ah and ("; auction house " .. ah) or ""), WHITE)
    end
    local how, e = self:EnchantHow(id), shipped()[id]
    if how.trainer then line(string.format("Enchanting trainers teach it (skill %d).", how.trainer), WHITE) end
    for _, iid in ipairs(how.formulas or {}) do itemLine(iid) end
    for _, iid in ipairs(how.items or {}) do itemLine(iid) end
    if how.seen then line("Seen on gear; GearGuide doesn't know where it comes from.", DIM) end
    if e and (how.trainer or how.formulas[1]) and not how.items[1] then
        local need, have = e.sk or 1, self:PlayerEnchantingSkill()
        if not have or have < need then line(string.format("Made by an enchanter (Enchanting %d).", need), DIM) end
        local reagents = self:EnchantReagentsText(id)
        if reagents then line("Reagents: " .. reagents, DIM) end
        local cost = self:EnchantCostText(id)
        if cost then line(cost, GOLD) end
    end
end

-- The tooltip of a suggestion (Recommended tab, Build Simulator): what it gives, what it's worth,
-- what's on the piece now, how to get it, the next best ones.
function ns:EnchantTooltip(tip, a, slotLabel)
    local best = a.best
    local WHITE, DIM, GREEN = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.4, 1, 0.4 }
    local function line(text, c, wrap) tip:AddLine(text, c[1], c[2], c[3], wrap) end
    line((slotLabel and (slotLabel .. ": ") or "") .. self:EnchantName(best.id), WHITE)
    if best.text then line(best.text, GREEN) end
    local p = best.e and best.e.p
    local d = self:EnchantProcDuration(best.id)
    if p and p.st and d then
        line(string.format("Counted as up %d%% of the time (about %.1f procs a minute, %d sec each)",
            math.floor((1 - math.exp(-p.ppm * PROC_HITS / 60 * d)) * 100 + 0.5), p.ppm * PROC_HITS, d), DIM, true)
    elseif p and p.dmg then
        line(string.format("Counted as %.1f damage per second (about %.1f procs a minute)",
            p.dmg * p.ppm * PROC_HITS / 60, p.ppm * PROC_HITS), DIM, true)
    end
    line(string.format("Worth %.1f for your spec", best.value), GOLD)
    if a.current == best.id then
        line("It's on this piece.", DIM)
    else
        line(string.format("Now: %s (%.1f)", a.current and self:EnchantName(a.current) or "no enchant", a.currentValue), DIM)
    end
    tip:AddLine(" ")
    self:AddEnchantHowLines(tip, best.id)
    if a.list[2] then
        local others = {}
        for i = 2, math.min(4, #a.list) do
            others[#others + 1] = string.format("%s %.1f", self:EnchantName(a.list[i].id), a.list[i].value)
        end
        tip:AddLine(" ")
        line("Next best: " .. table.concat(others, ", "), DIM, true)
    end
end

-- Formula or enhancement item -> the enchant it gives.
local byItem
function ns:EnchantForItem(itemId)
    if not byItem then
        byItem = {}
        for id, e in pairs(shipped()) do
            for _, iid in ipairs(e.f or {}) do byItem[iid] = id end
            for _, iid in ipairs(e.i or {}) do byItem[iid] = id end
        end
    end
    return byItem[itemId]
end

-- The kind of item an enchant goes on, for a class: the first of its subclasses (sword, cloth...)
-- the class can use. nil: the class can't use any.
local INDEX_INVTYPE = {}
for k, v in pairs(INVTYPE_INDEX) do INDEX_INVTYPE[v] = k end
local TWO_HANDED = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }  -- weapon subclasses
local function typicalItem(e, class)
    local eq
    for n = 1, 26 do if e.im and hasBit(e.im, n) and INDEX_INVTYPE[n] then eq = INDEX_INVTYPE[n] break end end
    for sc = 0, 20 do
        if not e.sm or hasBit(e.sm, sc) then
            local slot = eq
            if not slot and e.ic == 2 then slot = TWO_HANDED[sc] and "INVTYPE_2HWEAPON" or "INVTYPE_WEAPON" end
            if not slot and e.ic == 4 and sc == 6 then slot = "INVTYPE_SHIELD" end
            local item = slot and { c = e.ic or 4, sc = sc, eq = slot, rl = 60 }
            if item and ns:IsUsable(item, class, 60) then return item end
            if not e.sm then return nil end
        end
    end
    return nil
end

-- Specs (level 60) for which this enchant is the best of the ones for its slot: { "Fury Warrior" ... }
-- with class colors. Formulas and kits say so in their tooltips.
function ns:EnchantBestFor(id)
    if bestForCache[id] then return bestForCache[id] end
    local out = {}
    local e = shipped()[id]
    if e then
        for _, class in ipairs(ns.CLASS_LIST or {}) do
            local item = typicalItem(e, class)
            if item then
                for _, spec in ipairs(self:GetSpecs(class)) do
                    local ctx = { class = class, spec = spec.key, role = spec.role, level = 60 }
                    local weights = self:GetWeights(class, spec.key, 60)
                    local list = self:EnchantsFor(item, weights, ctx)
                    local mine
                    for _, x in ipairs(list) do if x.id == id then mine = x break end end
                    if mine and mine.value >= list[1].value - 1e-6 then
                        out[#out + 1] = self:ClassColorHex(class) .. spec.label .. " " .. self:ClassName(class) .. "|r"
                    end
                end
            end
        end
    end
    bestForCache[id] = out
    return out
end

---------------------------------------------------------------------------
-- Tooltips: gear shows its best enchant; Formulas and enhancement items, who it's the best for.
---------------------------------------------------------------------------
local MAX_SPECS = 5
function ns:AddEnchantLines(tip, link)
    if GearGuideDB and GearGuideDB.tipEnchant == false then return false end
    link = Plain(link)
    local id = link and ns.LinkToId(link)
    if not id then return false end
    local eid = self:EnchantForItem(id)
    if eid then
        local _, text = self:GetEnchant(eid)
        local line
        if not text and not (shipped()[eid].p) then
            line = "GearGuide: what this enchant gives isn't read yet"
        else
            local specs = self:EnchantBestFor(eid)
            if #specs == 0 then return false end
            local shown = {}
            for i = 1, math.min(MAX_SPECS, #specs) do shown[i] = specs[i] end
            if #specs > MAX_SPECS then shown[#shown + 1] = string.format("|cff999999and %d more|r", #specs - MAX_SPECS) end
            line = "GearGuide best enchant for: " .. table.concat(shown, ", ")
        end
        tip:AddLine(line, GOLD[1], GOLD[2], GOLD[3], true)
        return true
    end
    local item = self:GetItem(id)
    if item and not self:IsUsable(item, self:GetPlayerClass(), 60) then return false end
    local a = self:EnchantAdvice(link)
    if not a then return false end
    local text
    if a.current == a.best.id then
        text = string.format("GearGuide best enchant: %s (on it)", self:EnchantName(a.best.id))
    else
        text = string.format("GearGuide best enchant: %s (+%.1f)", self:EnchantName(a.best.id), a.gain)
    end
    tip:AddLine(text, GOLD[1], GOLD[2], GOLD[3], true)
    return true
end

---------------------------------------------------------------------------
-- Missing-enchant marks on the character window's slots: GearGuide's own small frames, laid over
-- the game's buttons (nothing of the game's is changed). Red edge: no enchant; yellow: a weak one.
---------------------------------------------------------------------------
local CHAR_SLOTS = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterShirtSlot",
    "CharacterChestSlot", "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot", "CharacterWristSlot",
    "CharacterHandsSlot", "CharacterFinger0Slot", "CharacterFinger1Slot", "CharacterTrinket0Slot",
    "CharacterTrinket1Slot", "CharacterBackSlot", "CharacterMainHandSlot", "CharacterSecondaryHandSlot",
    "CharacterRangedSlot" }
local MARK_COLORS = { none = { 0.95, 0.3, 0.25 }, weak = { 1, 0.82, 0 } }
ns.ENCHANT_MARK_COLORS = MARK_COLORS
local ENCHANT_ICON = "Interface\\Icons\\Trade_Engraving"
ns.ENCHANT_ICON = ENCHANT_ICON
local marks = {}
ns.EnchantMarkFrames = marks  -- (tests)

function ns:EnchantMarksEnabled() return not (GearGuideDB and GearGuideDB.enchantMarks == false) end

local function markFor(slot)
    if marks[slot] then return marks[slot] end
    local button = _G[CHAR_SLOTS[slot]]
    if not button then return nil end
    local f = CreateFrame("Frame", nil, button)
    f:SetSize(15, 15)
    f:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    f:SetFrameLevel((button:GetFrameLevel() or 0) + 6)
    f.edge = f:CreateTexture(nil, "ARTWORK")
    f.edge:SetAllPoints()
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexture(ENCHANT_ICON)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    marks[slot] = f
    return f
end

function ns:UpdateEnchantMarks()
    local on = self:EnchantMarksEnabled()
    for slot = 1, 18 do
        local link = on and GetInventoryItemLink and Plain(GetInventoryItemLink("player", slot)) or nil
        local a = link and self:EnchantAdvice(link)
        local color = a and MARK_COLORS[a.state]
        local f = (color or marks[slot]) and markFor(slot)
        if f then
            if color then f.edge:SetColorTexture(color[1], color[2], color[3], 1) end
            f:SetShown(color ~= nil)
        end
    end
end

local function refreshMarks()
    if PaperDollFrame and PaperDollFrame:IsShown() then pcall(ns.UpdateEnchantMarks, ns) end
end
ns:OnEnchantsChanged(function()
    refreshMarks()
    if ns.RefreshMini then pcall(ns.RefreshMini, ns) end
    if ns.RefreshUI then pcall(ns.RefreshUI, ns) end
end)

---------------------------------------------------------------------------
-- Report (/gg enchants): what was read and understood, for checking the list
---------------------------------------------------------------------------
function ns:EnchantReport(verbose)
    local total, withText, full, partial, noStats = 0, 0, 0, 0, 0
    local odd = {}
    for _, id in ipairs(self:EnchantIds()) do
        total = total + 1
        local e, text = self:GetEnchant(id)
        if text then
            withText = withText + 1
            local stats, complete = ns.ParseEnchantText(text)
            if not stats then noStats = noStats + 1
            elseif complete then full = full + 1
            else partial = partial + 1; odd[#odd + 1] = (e and e.n or ("#" .. id)) .. ": " .. text end
            if verbose and not stats then odd[#odd + 1] = (e and e.n or ("#" .. id)) .. ": " .. text .. " (not stats)" end
        end
    end
    ns.Print(string.format("Enchants: %d known, %d with their text read; %d understood, %d partly, %d not stats "
        .. "(procs and such).", total, withText, full, partial, noStats))
    for _, line in ipairs(odd) do ns.Print("  " .. line) end
    for _, id in ipairs(self:EnchantIds()) do
        local e = shipped()[id]
        if e and e.p and e.p.st then
            local d = self:EnchantProcDuration(id)
            ns.Print(string.format("  Proc %s: %s", self:EnchantName(id), d and (d .. " sec buff") or "buff duration not read yet"))
        end
    end
end

-- /gg enchants best: the best three for each piece you wear, for your spec, and what's on it now.
function ns:EnchantBestReport()
    local weights, ctx = self:GetScoringContext()
    local any = false
    for slot = 1, 18 do
        local link = GetInventoryItemLink and Plain(GetInventoryItemLink("player", slot))
        local item = link and self:ItemForEnchants(link)
        local list = item and self:EnchantsFor(item, weights, ctx) or {}
        if list[1] then
            any = true
            local parts = {}
            for i = 1, math.min(3, #list) do
                parts[i] = string.format("%s (%.1f)", self:EnchantName(list[i].id), list[i].value)
            end
            local cur = ns.LinkEnchant(link)
            local now = cur and string.format("%s (%.1f)", self:EnchantName(cur), (self:EnchantValue(cur, item, weights, ctx)))
                or "none"
            ns.Print(string.format("%s: %s. Now: %s", SLOT_LABELS[slot], table.concat(parts, ", "), now))
        end
    end
    if not any then ns.Print("No enchant suggestions: no enchant texts read yet (/gg enchants read).") end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED",
    "PLAYER_TALENT_UPDATE" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- The character window's marks follow it (a hook: the game's frame itself is untouched).
        if PaperDollFrame and PaperDollFrame.HookScript then PaperDollFrame:HookScript("OnShow", refreshMarks) end
        if C_Timer then
            C_Timer.After(10, function()  -- after the login burst; the tooltips of worn gear are cached by then
                pcall(readWorn)
                pcall(ns.ReadAllEnchantTexts, ns)
            end)
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        refreshMarks()
        if C_Timer then C_Timer.After(1, function() pcall(readWorn) end) end
    else  -- level or talents: other suggestions
        refreshMarks()
    end
end)
