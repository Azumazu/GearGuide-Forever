local _, ns = ...

local PICKS_PER_SLOT = 3

-- class/spec default to the player's; pass them to score items for another class or spec (gear browser).
-- ctx.role is the spec's role (MELEE/TANK/RANGED/CASTER/HEALER), ctx.spec the spec key.
function ns:GetScoringContext(class, specKey)
    class = class or self:GetPlayerClass()
    if not specKey then
        specKey = (class == self:GetPlayerClass()) and self:GetPlayerSpec() or (self:GetSpecs(class)[1] or {}).key
    end
    local spec = self:GetSpecInfo(class, specKey)
    local weights
    local custom = self:IsCustomWeights() and class == self:GetPlayerClass() and specKey == self:GetPlayerSpec()
    if custom then
        -- A copy: Score caches derived tables by identity, and the saved table changes in place.
        weights = {}
        for k, v in pairs(GearGuideCharDB.custom.weights) do weights[k] = v end
    else
        weights = self:GetWeights(class, specKey, UnitLevel("player"))
    end
    return weights,
        { class = class, spec = spec and spec.key, role = spec and spec.role or "MELEE", level = UnitLevel("player"),
          custom = custom or nil,  -- custom: the player's own stat weights (Settings) are in use
          wornSets = class == self:GetPlayerClass() and self.WornSets and self:WornSets() or nil }  -- set bonuses
end

-- Best `n` picks across all slots, biggest upgrade first (used by the mini UI).
-- Returns { {id, item, score, delta, groupLabel}, ... }.
function ns:GetTopPicks(n, hideCompleted)
    local class = self:GetPlayerClass()
    local all = {}
    for _, g in ipairs(self:BuildRecommendations().groups) do
        for _, p in ipairs(g.picks) do
            if not (hideCompleted and self:GetCompletion(p.id, class) == "done") then
                p.groupLabel = g.label
                all[#all + 1] = p
            end
        end
    end
    table.sort(all, function(a, b)
        if a.delta ~= b.delta then return a.delta > b.delta end
        return a.score > b.score
    end)
    -- Favorites first (still wanted ones, then acquired ones), then the best upgrades.
    local out, used = {}, {}
    local weights, ctx = self:GetScoringContext()
    local wanted, owned = {}, {}
    for _, id in ipairs(self:GetFavorites()) do
        local item = self:GetItem(id)
        if item then
            local pick = { id = id, item = item, score = self:Score(item, weights, ctx), delta = 0, favorite = true,
                groupLabel = ns.SlotLabel(item.eq) }
            if self:GetCompletion(id, class) == "done" then
                if not hideCompleted then owned[#owned + 1] = pick end
            else
                wanted[#wanted + 1] = pick
            end
        end
    end
    for _, list in ipairs({ wanted, all, owned }) do
        for _, p in ipairs(list) do
            if #out >= n then break end
            if not used[p.id] then
                used[p.id] = true
                p.favorite = p.favorite or self:IsFavorite(p.id)
                out[#out + 1] = p
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Current zone: which recommended items can be obtained right here?
---------------------------------------------------------------------------
-- The player's location: zone (or instance) name, world map ID and whether inside an instance.
function ns:CurrentZone()
    local name = ns.Plain(GetRealZoneText and GetRealZoneText()) or ""
    local mapID = C_Map and C_Map.GetBestMapForUnit and ns.Plain(C_Map.GetBestMapForUnit("player"))
    local inInstance = IsInInstance and ns.Plain(IsInInstance()) or false
    return name, mapID, inInstance and true or false
end

-- Is this source in the given zone? Zones match by name (works for instances and the client's
-- language) or by world map for outdoor spawns. Dungeon entrances on an outdoor map don't count:
-- those drops are inside the dungeon.
function ns.SourceInZone(s, zoneName, mapID, inInstance)
    if s.t == "craft" then return false end  -- crafted: the recipe's location isn't where the item drops
    if zoneName ~= "" then
        if s.z and ns.ZoneName(s.z) == zoneName then return true end
        for _, entry in ipairs(s.loc or {}) do
            if entry.e and ns.ZoneName(entry.e) == zoneName then return true end
        end
    end
    if mapID and not inInstance then
        for _, entry in ipairs(s.loc or {}) do
            if not entry.e and entry.m == mapID then return true end
        end
    end
    return false
end

-- Recommended items obtainable in the current zone: upgrades for the player's spec and favorites
-- still wanted, best upgrade first. Each pick carries .zoneSource (the matching source).
-- Returns picks, zoneName.
function ns:GetZonePicks(n)
    local zoneName, mapID, inInstance = self:CurrentZone()
    local class = self:GetPlayerClass()
    local candidates, seen = {}, {}
    local worldHere = self:WorldDropsInZone(zoneName)
    local function consider(p)
        if seen[p.id] or self:GetCompletion(p.id, class) == "done" then return end
        seen[p.id] = true
        p.zoneSource, p.chestOnly = nil, nil  -- picks are shared (cached): drop the last zone's match
        local chest
        for _, s in ipairs(self:GetSources(p.id)) do
            if ns.SourceInZone(s, zoneName, mapID, inInstance) then
                if s.k ~= "object" then
                    p.zoneSource = s  -- a creature, boss, vendor or quest here: best kind of match
                    break
                end
                chest = chest or s
            end
        end
        p.zoneSource = p.zoneSource or chest
        if not p.zoneSource then
            -- A BoE world drop creatures here can drop. Rare like random chest loot, so listed
            -- with it after the zone's own sources.
            local w = worldHere[p.id]
            if w then
                chest = { t = "world", n = string.format("any of %d creature%s here, each", w[2], w[2] == 1 and "" or "s"),
                          dc = w[1], k = "boe" }
                p.zoneSource = chest
            end
        end
        if p.zoneSource then
            p.chestOnly = p.zoneSource == chest
            p.favorite = self:IsFavorite(p.id)
            candidates[#candidates + 1] = p
        end
    end
    for _, g in ipairs(self:BuildRecommendations().groups) do
        for _, list in ipairs({ g.upgrades or {}, g.beyond or {} }) do  -- beyond: in that raid, it's in reach
            for _, p in ipairs(list) do
                p.groupLabel = g.label
                consider(p)
            end
        end
    end
    local weights, ctx = self:GetScoringContext()
    for _, id in ipairs(self:GetFavorites()) do
        local item = self:GetItem(id)
        if item then
            consider({ id = id, item = item, score = self:Score(item, weights, ctx), delta = 0,
                groupLabel = ns.SlotLabel(item.eq) })
        end
    end
    table.sort(candidates, function(a, b)
        if (a.favorite and 1 or 0) ~= (b.favorite and 1 or 0) then return a.favorite == true end
        if (a.chestOnly and 1 or 0) ~= (b.chestOnly and 1 or 0) then return not a.chestOnly end  -- random chest loot last
        return (a.delta or 0) > (b.delta or 0)
    end)
    local out = {}
    for i = 1, math.min(n or #candidates, #candidates) do out[i] = candidates[i] end
    return out, zoneName
end

-- Returns item record, link and id for what's in an equipment slot.
function ns:ItemForSlot(slotId)
    local link = GetInventoryItemLink("player", slotId)
    if not link then return nil end
    local id = ns.LinkToId(link)
    -- Live link first: it carries random-suffix stats ("of the Bear") the database record lacks.
    return self:ItemFromLink(link) or self:GetItem(id), link, id
end

-- The spec's weapon setup at the player's level ("dual", "twohand", "onehand", "shield", "caster").
function ns:WeaponSetup(class, specKey, level)
    class = class or self:GetPlayerClass()
    local spec = self:GetSpecInfo(class, specKey or (class == self:GetPlayerClass() and self:GetPlayerSpec()))
    local setup = spec and ns.SPEC_HANDS[class] and ns.SPEC_HANDS[class][spec.key] or "caster"
    local dwLevel = ns.DUAL_WIELD[class]
    if setup == "dual" and (not dwLevel or (level or 60) < dwLevel) then
        setup = (class == "ROGUE") and "onehand" or "twohand"  -- can't dual wield yet
    end
    return setup
end

-- Which hand groups an item counts for under a weapon setup. One-handers fill both hands when
-- dual wielding; off-hand frills and shields only where the spec uses them; no off-hand for two-handers.
local HAND_GROUPS = {
    INVTYPE_WEAPON         = { dual = { "MAINHAND", "OFFHAND" }, twohand = { "MAINHAND" }, onehand = { "MAINHAND" },
                               shield = { "MAINHAND" }, caster = { "MAINHAND" } },
    INVTYPE_WEAPONMAINHAND = { dual = { "MAINHAND" }, twohand = { "MAINHAND" }, onehand = { "MAINHAND" },
                               shield = { "MAINHAND" }, caster = { "MAINHAND" } },
    INVTYPE_2HWEAPON       = { twohand = { "MAINHAND" }, caster = { "MAINHAND" } },
    INVTYPE_WEAPONOFFHAND  = { dual = { "OFFHAND" } },
    INVTYPE_SHIELD         = { shield = { "OFFHAND" }, caster = { "OFFHAND" } },
    INVTYPE_HOLDABLE       = { caster = { "OFFHAND" } },
}
local NO_OFFHAND = { twohand = true, onehand = true }

-- What a hand item is measured against, when the hands don't compare slot by slot: a two-hander
-- worn fills both hands, so an off-hand (or a one-hander, where the spec pairs it with one) is
-- held against its half; a two-hander you'd wear replaces main and off hand both.
-- hands: { main = score, off = score, twoHand = worn main hand is a two-hander }. nil: the usual
-- baseline (the slot's own worn item).
function ns.HandBaseline(groupKey, eq, hands, setup)
    if not hands then return nil end
    if groupKey == "MAINHAND" and eq == "INVTYPE_2HWEAPON" then return hands.main + hands.off end
    if not hands.twoHand then return nil end
    if groupKey == "OFFHAND" then return hands.main / 2 end
    if groupKey == "MAINHAND" then return NO_OFFHAND[setup] and hands.main or hands.main / 2 end
    return nil
end

-- Specs whose talents need one weapon type in the hands (main and off hand; ranged unaffected).
-- Assassination rogues build around Backstab/Ambush and dagger talents once the tree matures.
local WEAPON_ONLY = {
    ROGUE = { ASSASSINATION = { minLevel = 40, subclasses = { [15] = true } } },  -- 15 = dagger
}
local HAND_SLOTS = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_2HWEAPON = true }

function ns.WeaponTypeAllowed(item, class, specKey, level)
    local rule = WEAPON_ONLY[class] and WEAPON_ONLY[class][specKey]
    if not rule or (level or 1) < rule.minLevel or not HAND_SLOTS[item.eq] then return true end
    return item.c == ns.ITEM_CLASS_WEAPON and rule.subclasses[item.sc or -1] == true
end

local SINGLE = {}  -- group -> { group }: shared, read-only (no new table per item and pass)
function ns:GroupsForItem(item, setup)
    local hands = HAND_GROUPS[item.eq]
    if hands then return hands[setup] end
    local group = ns.EQUIPLOC_GROUP[item.eq]
    if not group then return nil end
    local one = SINGLE[group]
    if not one then one = { group }; SINGLE[group] = one end
    return one
end

-- "Should use", beyond "can use": stats the spec values, and the best armor type.
local PRIMARY = { STR = true, AGI = true, INT = true, SPI = true, AP = true, RAP = true, SP = true, HEAL = true,
    MP5 = true, CRIT = true, HIT = true, SCRIT = true, SHIT = true, HASTE = true, EXPERTISE = true,
    DEF = true, DODGE = true, PARRY = true, BLOCK = true }

-- Returns statsOk, armorOk.
--   statsOk: an item carrying primary stats must have some the spec values (no Intellect robes for
--            rogues, no Strength rings for mages); weapons must score above zero for the spec.
--   armorOk: body armor is the best type the class wears at the item's level (cloaks/jewelry exempt).
-- Healers: gear made for tanks and damage dealers (strength, agility, defense and avoidance,
-- expertise, attack power, hit) isn't healer gear even when its spell power or stamina scores a
-- little, unless it says +healing. roleOk = false: listed only when a slot has no healer gear.
local NOT_HEALER = { STR = true, AGI = true, AP = true, RAP = true, HIT = true, SHIT = true, EXPERTISE = true,
    DEF = true, DODGE = true, PARRY = true, BLOCK = true }
local function healerGear(item)
    local st = item.st or {}
    if (st.HEAL or 0) > 0 then return true end
    for stat in pairs(st) do
        if NOT_HEALER[stat] then return false end
    end
    return true
end
ns.IsHealerGear = healerGear  -- (tests)

-- statsOk, armorOk, roleOk
function ns:IsSuitable(item, weights, ctx, score)
    local hasPrimary, core = false, 0
    for stat, v in pairs(item.st or {}) do
        if PRIMARY[stat] then
            hasPrimary = true
            core = core + v * (weights[stat] or 0)
        end
    end
    local statsOk = not (hasPrimary and core <= 0)
    if item.c == ns.ITEM_CLASS_WEAPON and (score or 0) <= 0 then statsOk = false end
    local armorOk = true
    local sc = item.sc or 0
    if item.c == ns.ITEM_CLASS_ARMOR and sc >= 1 and sc <= 4 and item.eq ~= "INVTYPE_CLOAK" then
        armorOk = sc == self:ArmorMax(ctx.class, math.max(ctx.level, ns.EffectiveLevel(item)))
    end
    local roleOk = ctx.role ~= "HEALER" or healerGear(item)
    return statsOk, armorOk, roleOk
end

local MIN_QUALITY = 2  -- Enum.ItemQuality.Uncommon (default; Settings: GearGuideDB.minQuality)

-- Average item level of what you wear: 17 slots (shirt and tabard left out), an empty slot counts 0,
-- a two-hander counts for the off hand too.
local AVG_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
function ns:PlayerItemLevel()
    local total, mainIl, twoHand = 0, 0, false
    for _, slot in ipairs(AVG_SLOTS) do
        local link = GetInventoryItemLink and ns.Plain(GetInventoryItemLink("player", slot))
        local il = 0
        if link then
            local _, _, _, ilvl, _, _, _, _, eq = ns.GetItemInfo(link)
            local it = self:GetItem(ns.LinkToId(link))
            il = tonumber(ns.Plain(ilvl)) or (it and it.il) or 0
            eq = ns.Plain(eq) or (it and it.eq)
            if slot == 16 then mainIl, twoHand = il, eq == "INVTYPE_2HWEAPON" end
        elseif slot == 17 and twoHand then
            il = mainIl
        end
        total = total + il
    end
    return total / #AVG_SLOTS
end

-- At max level the recommendations keep to content your gear is ready for (Settings), by your
-- average item level: 5-man dungeons first, raids as you get there (Bis.lua). Returns that item
-- level, or nil when it doesn't apply.
function ns:ReachLevel(level)
    if GearGuideDB.reachFilter == false then return nil end
    local max = (GetMaxPlayerLevel and ns.Plain(GetMaxPlayerLevel())) or 60
    if (level or UnitLevel("player")) < max then return nil end
    return self:PlayerItemLevel()
end

-- Below max level: how far above your level the dungeons for you go (Recommended tab). Gear at
-- level L is about item level L + 5; every 2 item levels you're ahead of that (or behind) lets you
-- try a dungeon one level higher (or lower): 0 to 5 levels above yours. nil at max level, or with
-- the setting off.
local LEVEL_GEAR_LEAD = 5
local PATH_LOOT_LEVELS = 3   -- a dungeon's loot counts up to this many levels past its reach
local function levelAhead(level, ilvl)
    local lead = math.floor((ilvl - (level + LEVEL_GEAR_LEAD)) / 2)
    return 2 + math.max(-2, math.min(3, lead))
end
ns.PathLevelAhead = levelAhead  -- (tests)

function ns:LevelingReach(level)
    if GearGuideDB.levelPath == false then return nil end
    level = level or ns.Plain(UnitLevel("player")) or 1
    local max = (GetMaxPlayerLevel and ns.Plain(GetMaxPlayerLevel())) or 60
    if level >= max then return nil end
    return level + levelAhead(level, self:PlayerItemLevel())
end

-- One recommendation pass walks the whole item database (~11.7k items), and several places read
-- it (Recommended tab, mini tracker, zone picks, creature tooltips, gear pop-ups). The result is
-- cached until something it depends on changes: RequestRefresh (gear, level, spec, settings,
-- ignore list, new sources, new items) bumps the generation; level/class/spec are checked too.
-- Callers only read the result (GetZonePicks resets its per-zone fields on each use).
local recCache, recKey
local recGen = 0
function ns:InvalidateRecommendations() recGen = recGen + 1 end

local buildRecommendations
function ns:BuildRecommendations()
    local key = recGen .. "|" .. tostring(self:GetPlayerClass()) .. "|" .. tostring(self:GetPlayerSpec())
        .. "|" .. tostring(UnitLevel("player")) .. "|" .. tostring(self:IsCustomWeights())
    if recCache and recKey == key then return recCache end
    recCache, recKey = buildRecommendations(self), key
    return recCache
end

function buildRecommendations(self)
    local minQ = tonumber(GearGuideDB.minQuality) or MIN_QUALITY
    local weights, ctx = self:GetScoringContext()
    local level = ctx.level
    local minL = math.max(1, level - GearGuideDB.levelBehind)
    local maxL = level + GearGuideDB.levelAhead
    local setup = self:WeaponSetup(ctx.class, ctx.spec, level)
    local reach = self:ReachLevel(level)  -- nil: every source counts
    -- Below max level the dungeons for your level (GearingPath) are judged by their loot up to the
    -- levels you can aim for: those items are kept apart ("ahead"), out of the picks.
    local listedMax = maxL
    local pathTop = self:LevelingReach(level)
    if pathTop then maxL = math.max(maxL, pathTop + PATH_LOOT_LEVELS) end

    local buckets = {}
    for _, id in ipairs(self:AllItemIds()) do
        local item = self:GetItem(id)
        local eff = ns.EffectiveLevel(item)
        -- Uncommon (green) and better only: common/poor gear is vendor filler, not worth a slot
        -- in the list (favorites are added separately and still show). Cheap checks first.
        local groups = (item.q or 1) >= minQ and eff >= minL and eff <= maxL and self:GroupsForItem(item, setup)
        if groups and not self:IsIgnored(id) and not self:RaidGearTooEarly(item, level)
            and self:ShowsItem(id) and self:IsUsable(item, ctx.class, level)
            and ns.WeaponTypeAllowed(item, ctx.class, ctx.spec, level)
            -- Settings > Recommendations: PvE/PvP gear, crafted gear by profession (GearFilters.lua)
            and (not self.PassesGearKind or self:PassesGearKind(id, item, GearGuideDB.gearKind))
            and (not self.PassesCraftFilter or self:PassesCraftFilter(id, GearGuideDB.craftFilter)) then
            local score = self:Score(item, weights, ctx)
            local statsOk, armorOk, roleOk = self:IsSuitable(item, weights, ctx, score)
            -- Nothing to recommend about an item the spec gets no value from (stat-less relics,
            -- placeholder armor): it would only crowd out real picks with "0.0".
            if statsOk and score > 0 then
                for _, group in ipairs(groups) do
                    local list = buckets[group]
                    if not list then list = {}; buckets[group] = list end
                    -- beyond: from content your gear isn't ready for yet (only the zone view uses it:
                    -- inside that raid, its loot is right there)
                    list[#list + 1] = { id = id, item = item, score = score, armorOk = armorOk, roleOk = roleOk,
                        beyond = reach and self:ItemReach(id, item) > reach or nil,
                        ahead = eff > listedMax or nil }
                end
            end
        end
    end

    -- The hands as worn (ns.HandBaseline).
    local hands
    do
        local main, off = self:ItemForSlot(16), self:ItemForSlot(17)
        hands = { main = main and self:Score(main, weights, ctx) or 0, off = off and self:Score(off, weights, ctx) or 0,
            twoHand = main ~= nil and main.eq == "INVTYPE_2HWEAPON" }
    end
    local result = { minL = minL, maxL = listedMax, groups = {}, setup = setup, reach = reach, hands = hands }
    for _, grp in ipairs(ns.SLOT_GROUPS) do
      if not (grp.key == "OFFHAND" and NO_OFFHAND[setup]) then
        -- Baseline is the weakest equipped slot of the group, so a ring that beats
        -- your worse ring still counts as an upgrade.
        local eqScore, eqLink
        local equippedIds = {}
        for _, slot in ipairs(grp.inv) do
            local item, link, id = self:ItemForSlot(slot)
            if id then equippedIds[id] = true end
            local s = item and self:Score(item, weights, ctx) or 0
            if eqScore == nil or s < eqScore then eqScore, eqLink = s, link end
        end

        local list = buckets[grp.key] or {}
        table.sort(list, function(a, b) return a.score > b.score end)
        -- Gear for your role first (healers: healer gear, IsSuitable); others only when this slot
        -- has none. Then the best armor type of those; lower types just when there's none in range
        -- (low levels), so healer mail beats tank plate.
        local anyRole = false
        for _, p in ipairs(list) do
            if p.roleOk and not equippedIds[p.id] then anyRole = true break end
        end
        local anyBestArmor = false
        for _, p in ipairs(list) do
            if p.armorOk and (p.roleOk or not anyRole) and not equippedIds[p.id] then anyBestArmor = true break end
        end
        local picks, upgrades, beyond, ahead = {}, {}, {}, {}
        for _, p in ipairs(list) do
            if not equippedIds[p.id] and (p.roleOk or not anyRole) and (p.armorOk or not anyBestArmor) then
                p.delta = p.score - (ns.HandBaseline(grp.key, p.item.eq, hands, setup) or eqScore)
                if p.ahead then
                    if p.delta > 0 then ahead[#ahead + 1] = p end
                elseif p.beyond then
                    if p.delta > 0 then beyond[#beyond + 1] = p end
                else
                    if #picks < PICKS_PER_SLOT then picks[#picks + 1] = p end
                    if p.delta > 0 then upgrades[#upgrades + 1] = p end  -- every real upgrade (zone view)
                end
            end
        end
        result.groups[#result.groups + 1] = {
            key = grp.key, label = grp.label,
            equippedLink = eqLink, equippedScore = eqLink and eqScore or nil,
            picks = picks, upgrades = upgrades, beyond = beyond, ahead = ahead,
        }
      end
    end
    return result
end

---------------------------------------------------------------------------
-- Gearing path (max level): where to go for upgrades now, and what opens next. 5-man dungeons are
-- in reach from the start; raids join as your average item level gets to them (Bis.lua).
---------------------------------------------------------------------------
local PATH_PLACES = 4

-- nil below max level (or with the setting off); else { ilvl, places = { { inst, count, gain, ups } }
-- (best first), next = { inst, entry } or nil (every raid in reach) }. A place's gain adds up the
-- best upgrade it has for each slot; count is how many upgrades it has; ups lists them, best first.
-- withAhead: also loot above the listed level range (leveling: what the dungeon drops for you).
local function placeFor(inst, rec, withAhead)
    local gain, seen, ups = 0, {}, {}
    for _, g in ipairs(rec.groups) do
        local best = 0
        for _, list in ipairs({ g.upgrades, withAhead and g.ahead or {} }) do
            for _, p in ipairs(list) do
                if inst.items[p.id] then
                    if not seen[p.id] then seen[p.id] = true; ups[#ups + 1] = p end
                    if p.delta > best then best = p.delta end
                end
            end
        end
        gain = gain + best
    end
    if #ups == 0 then return nil end
    table.sort(ups, function(a, b) return a.delta > b.delta end)
    return { inst = inst, count = #ups, gain = gain, ups = ups }
end

local function bestFirst(places)
    table.sort(places, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.inst.name < b.inst.name
    end)
    for i = #places, PATH_PLACES + 1, -1 do places[i] = nil end
    return places
end

-- Leveling: { leveling = true, ilvl, level, top, places, nextDungeon = inst or nil }. 5-man
-- dungeons from a level below yours up to `top` (LevelingReach).
local function levelingPath(self, rec)
    local level = ns.Plain(UnitLevel("player")) or 1
    local top = self:LevelingReach(level)
    if not top then return nil end
    local places, nextDungeon = {}, nil
    for _, inst in ipairs(self:InstanceIndex().list) do
        if not inst.raid and inst.minL and inst.maxL then
            if inst.minL <= top and inst.maxL >= level - 1 then
                places[#places + 1] = placeFor(inst, rec, true)
            elseif inst.minL > top and (not nextDungeon or inst.minL < nextDungeon.minL) then
                nextDungeon = inst
            end
        end
    end
    return { leveling = true, ilvl = self:PlayerItemLevel(), level = level, top = top,
        places = bestFirst(places), nextDungeon = nextDungeon }
end

function ns:GearingPath()
    local rec = self:BuildRecommendations()
    local ilvl = rec.reach
    if not ilvl then return levelingPath(self, rec) end
    local places = {}
    for _, inst in ipairs(self:InstanceIndex().list) do
        local entry = inst.raid and self:RaidEntry(inst)
        if not inst.raid or (entry and entry <= ilvl) then
            places[#places + 1] = placeFor(inst, rec)
        end
    end
    bestFirst(places)
    local nextRaid, open = nil, 0
    for _, step in ipairs(self:RaidSteps()) do
        if step.entry > ilvl then nextRaid = step break end
        open = open + 1
    end
    return { ilvl = ilvl, places = places, next = nextRaid, raidsOpen = open }
end
