local _, ns = ...

---------------------------------------------------------------------------
-- Content tiers and best in slot.
--
-- Tiers: Pre-raid (dungeons, quests, crafting, vendors, world drops: WoW Forever's new dungeons
-- and zones too), Molten Core and Blackwing Lair. Best in slot is worked out from GearGuide's own
-- spec weights and scoring at level 60, not from any community list (there are none for Forever's
-- new content). Tiers are cumulative for BiS: the MC tier is everything pre-raid plus MC loot, so
-- a pre-raid item that MC doesn't beat stays BiS there too.
--
-- Cost: one pass per spec (~28) over the level 45+ gear, run one spec per frame and cached. New
-- items or sources (InvalidateSourceIndexes) invalidate it; gear, level or spec changes don't
-- (BiS doesn't depend on them). While a rebuild runs, the last result keeps serving tooltips.
---------------------------------------------------------------------------

ns.BIS_TIERS = {
    { key = "PRE", label = "Pre-raid", long = "Pre-raid" },
    { key = "MC", label = "MC", long = "Molten Core" },
    { key = "BWL", label = "BWL", long = "Blackwing Lair" },
}
local TIER_RANK = { PRE = 1, MC = 2, BWL = 3 }
local TIER_KEYS = { "PRE", "MC", "BWL" }
local TIER_BY_KEY = {}
for _, t in ipairs(ns.BIS_TIERS) do TIER_BY_KEY[t.key] = t end

-- "MC" / "Molten Core" for a tier key.
function ns.BisTierLabel(key, long)
    local t = TIER_BY_KEY[key]
    return t and (long and t.long or t.label) or nil
end

-- Pre-raid means level 60 gear: the lowest level that counts (BiS candidates, Gear Browser filter).
ns.BIS_MIN_LEVEL = 50

-- Raid areas: MC and BWL are tiers; the other raids' loot (Onyxia, ZG, AQ, Naxxramas, and Forever's
-- Barrow Deeps and Hyjal Summit) is in none.
local RAID_AREAS = { [2717] = "MC", [2677] = "BWL", [2159] = "OTHER", [1977] = "OTHER", [3429] = "OTHER",
    [3428] = "OTHER", [3456] = "OTHER" }
-- Learned sources carry zone names: the client's (localized, from the area IDs) and English ones.
local RAID_NAMES = { ["molten core"] = "MC", ["blackwing lair"] = "BWL", ["onyxia's lair"] = "OTHER",
    ["zul'gurub"] = "OTHER", ["ruins of ahn'qiraj"] = "OTHER", ["ahn'qiraj temple"] = "OTHER",
    ["temple of ahn'qiraj"] = "OTHER", ["naxxramas"] = "OTHER",
    ["barrow deeps"] = "OTHER", ["the barrow deeps"] = "OTHER", ["hyjal summit"] = "OTHER" }  -- Forever's own raids
local namesLocalized = false

local function raidOf(z)
    if type(z) == "number" then return RAID_AREAS[z] end
    if type(z) ~= "string" then return nil end
    if not namesLocalized then
        namesLocalized = true
        for area, tier in pairs(RAID_AREAS) do
            local name = ns.ZoneName(area)
            if type(name) == "string" then RAID_NAMES[name:lower()] = tier end
        end
    end
    local tier = RAID_NAMES[z:lower()]
    if tier then return tier end
    local kinds = GearGuideLearned and GearGuideLearned.instanceZones
    return kinds and kinds[z] == "raid" and "OTHER" or nil  -- a raid only known from loot
end

-- Every raw source of an item: shipped (Data.lua), learned and shared. Raw on purpose: GetSources
-- merges locations per item and keeps 3,000 at most, which a pass over all gear would churn.
local function eachSource(id, fn)
    local data = GearGuide_Data
    local dbItem = data.items[id]
    for _, s in ipairs(dbItem and dbItem.src or {}) do
        if type(s) == "number" then s = data.sources and data.sources[s] end
        if type(s) == "table" then fn(s) end
    end
    for _, store in ipairs({ GearGuideLearned.sources, GearGuideLearned.shared }) do
        local list = store and store[id]
        for _, s in ipairs(type(list) == "table" and list or {}) do
            if type(s) == "table" then fn(s) end
        end
    end
    if GearGuide_WorldDrops and GearGuide_WorldDrops.items[id] then fn({ t = "world" }) end
end

-- Quest, vendor and crafted gear that needs a raid (a boss's head, Fiery Cores) isn't told apart by
-- its source. Item level is: up to the best dungeon loot it's pre-raid, up to the best Molten Core
-- loot it's MC-era, above that BWL-era. Both bounds come from the shipped drops (il 65 and 78 today).
-- (MC trash carries il 61 epics, so MC's weakest loot can't be the bound.)
local gate
local function itemLevelGate()
    if gate then return gate end
    local data = GearGuide_Data
    local dungeons = {}  -- instance areas (spawns with an entrance) that aren't raids
    for _, loc in pairs(data.locs or {}) do
        for _, entry in ipairs(type(loc) == "table" and loc or {}) do
            if type(entry) == "table" and entry.e and not RAID_AREAS[entry.e] then dungeons[entry.e] = true end
        end
    end
    local dungeonMax, mcMax
    for _, dbItem in pairs(data.items or {}) do
        if type(dbItem) == "table" and dbItem.il and dbItem.eq and dbItem.src then
            local inDungeon, mcOnly, drops = false, true, 0
            for i, s in ipairs(dbItem.src) do
                if type(s) == "number" then s = data.sources and data.sources[s] end
                if type(s) == "table" and s.t == "drop" then
                    drops = drops + 1
                    local dc = type(dbItem.dc) == "table" and dbItem.dc[i] or nil
                    if dungeons[s.z] and (not dc or dc <= 0 or dc >= 0.5) then inDungeon = true end  -- not rare world drops
                    if s.z ~= 2717 then mcOnly = false end
                end
            end
            if inDungeon then dungeonMax = math.max(dungeonMax or 0, dbItem.il) end
            if drops > 0 and mcOnly then mcMax = math.max(mcMax or 0, dbItem.il) end
        end
    end
    gate = { pre = dungeonMax or 65, mc = mcMax or 78, dungeons = dungeons }
    return gate
end
ns.BisItemLevelGate = function() return itemLevelGate() end  -- (tests)

-- Is this zone (area ID or name) a dungeon? Shipped instance areas, and by name the Gear Browser's
-- dungeon list (WoW Forever's new dungeons included) and dungeons the player looted in.
local dungeonNames
local function nameKey(name) return (name:lower():gsub("^the%s+", "")) end
local function dungeonOf(z)
    if type(z) == "number" then return itemLevelGate().dungeons[z] == true end
    if type(z) ~= "string" then return false end
    if not dungeonNames then
        dungeonNames = {}
        for _, inst in ipairs(ns:InstanceIndex().list) do
            if not inst.raid then dungeonNames[nameKey(inst.name)] = true end
        end
        for name, kind in pairs(GearGuideLearned.instanceZones or {}) do
            if kind ~= "raid" then dungeonNames[nameKey(name)] = true end
        end
    end
    return dungeonNames[nameKey(z)] == true
end

-- The tiers one source belongs to (nil: none of them, e.g. PvP rewards or other raids).
local function sourceTier(s, item)
    if s.t == "pvp" or s.t == "start" then return nil end
    local raid = raidOf(s.z)
    if raid then return raid ~= "OTHER" and raid or nil end  -- in a raid: that raid, quests there too
    local g = itemLevelGate()
    local il = item.il or 0
    if il <= g.pre then return "PRE" end  -- dungeon-level gear, wherever it's from
    if s.t == "drop" and dungeonOf(s.z) then return "PRE" end  -- any dungeon's loot, Forever's new ones too
    -- Above dungeon level: drops in the open world or with no zone on record are world bosses or
    -- raid bosses the data doesn't place (Sapphiron): no tier. Quest, vendor and crafted gear needs
    -- a raid (a boss's head, Fiery Cores): MC-era up to MC's best loot, BWL-era above.
    if s.t == "drop" or s.t == "world" then return nil end
    return il <= g.mc and "MC" or "BWL"
end

-- id -> { PRE = true, MC = true, ... } (every tier a source puts it in) and id -> earliest tier rank.
local tierSets, tierRank
-- yield: the async BiS build's coroutine.yield, called every TIER_CHUNK items (reading every
-- item's sources in one frame can run past the game's script time limit). The tables are
-- published only when complete, so a lookup during the build never sees half of them.
local TIER_CHUNK = 300
local tierEpoch = 0  -- bumped by InvalidateBis: a pass that saw a data change mid-way isn't kept
local tierBuilt = -1 -- the epoch the published tables are from (older: stale, kept until replaced)
local function buildTiers(self, yield)
    local epoch = tierEpoch
    local sets, ranks = {}, {}
    for n, id in ipairs(self:AllItemIds()) do
        if yield and n % TIER_CHUNK == 0 then yield() end
        local item = self:GetItem(id)
        if item and ns.EQUIPLOC_GROUP[item.eq] and not item.hr then  -- hr: PvP rank gear
            local set, rank
            eachSource(id, function(s)
                local tier = sourceTier(s, item)
                if tier then
                    set = set or {}
                    set[tier] = true
                    rank = math.min(rank or 9, TIER_RANK[tier])
                end
            end)
            if set and self:IsPvPGear(id, item) then set, rank = nil, nil end  -- tiers are PvE content
            sets[id], ranks[id] = set, rank
        end
    end
    if epoch == tierEpoch then tierSets, tierRank, tierBuilt = sets, ranks, epoch end
    return sets, ranks
end

-- The tier tables for lookups: the last complete ones, even from before the latest data change
-- (the background BiS build replaces them; GetBis starts it). Built here only the very first time:
-- redoing the whole pass in one frame after every shared source would stutter the Gear Browser.
local function tiers(self)
    if not tierSets then buildTiers(self)
    elseif tierBuilt ~= tierEpoch then self:GetBis() end
    return tierSets, tierRank
end

-- Set of tiers the item is in ({ PRE = true, MC = true }), or nil. Gear Browser "Content" filter.
function ns:ItemTiers(id)
    return (tiers(self))[id]
end

-- Whether the item counts in a tier, earlier tiers included (a pre-raid piece is still worn in MC
-- until MC loot beats it). Gear Browser "Content" filter.
function ns:ItemInTierUpTo(id, tierKey)
    local _, ranks = tiers(self)
    local rank = ranks[id]
    return rank ~= nil and TIER_RANK[tierKey] ~= nil and rank <= TIER_RANK[tierKey]
end

---------------------------------------------------------------------------
-- Content within reach (max level): 5-man dungeons first, then raids as your gear gets there.
-- A raid takes about the item level of its loot less REACH_GAP (its median rare and epic gear: MC
-- 66, ZG 68, AQ20 72, Onyxia and BWL 76, AQ40 77, Naxxramas 83 today). Worked out from the data,
-- so new raids get their place on their own.
---------------------------------------------------------------------------
local REACH_GAP = 8
local reachCache = {}  -- id -> { average item level it takes, the raid (instance) or nil }

-- The average item level a raid takes, or nil (no rare or epic gear of it known).
function ns:RaidEntry(inst)
    if inst.entry == nil then
        local ils = {}
        for id in pairs(inst.items) do
            local it = self:GetItem(id)
            if it and it.il and (it.q or 0) >= 3 and ns.EQUIPLOC_GROUP[it.eq] then ils[#ils + 1] = it.il end
        end
        table.sort(ils)
        inst.entry = #ils > 0 and (ils[math.floor((#ils + 1) / 2)] - REACH_GAP) or false
    end
    return inst.entry or nil
end

-- What one source takes: 0 for anyone at max level (5-man dungeons, quests, vendors, crafting, world
-- drops), a raid's entry level for its loot, the item's level less REACH_GAP for gear above dungeon
-- level from elsewhere (world bosses; quest, vendor and crafted gear that needs raid materials).
local function sourceReach(self, s, item, index)
    if s.t == "pvp" or s.t == "start" then return 0 end
    local inst = s.z and index.find(s.z)
    local il = item.il or 0
    if inst and inst.raid then return self:RaidEntry(inst) or (il - REACH_GAP), inst end
    if raidOf(s.z) then return il - REACH_GAP end  -- a raid the index doesn't have
    if il <= itemLevelGate().pre or s.t == "world" then return 0 end
    if s.t == "drop" and (inst or dungeonOf(s.z)) then return 0 end  -- a 5-man's loot
    return il - REACH_GAP
end

-- The average item level an item takes to get (0: anyone), and the raid it's from (or nil). The
-- easiest of its sources counts.
function ns:ItemReach(id, item)
    local hit = reachCache[id]
    if hit then return hit[1], hit[2] end
    item = item or self:GetItem(id)
    local need, where
    if item then
        local index = self:InstanceIndex()
        eachSource(id, function(s)
            local r, inst = sourceReach(self, s, item, index)
            if not need or r < need then need, where = r, inst end
        end)
    end
    need = math.max(0, need or 0)
    reachCache[id] = { need, where }
    return need, where
end

-- Raids by the item level they take: { { inst =, entry = } }.
function ns:RaidSteps()
    local out = {}
    for _, inst in ipairs(self:InstanceIndex().list) do
        local entry = inst.raid and self:RaidEntry(inst)
        if entry then out[#out + 1] = { inst = inst, entry = entry } end
    end
    table.sort(out, function(a, b)
        if a.entry ~= b.entry then return a.entry < b.entry end
        return a.inst.name < b.inst.name
    end)
    return out
end

---------------------------------------------------------------------------
-- Best in slot
---------------------------------------------------------------------------
local BIS_LEVEL = 60
local MIN_LEVEL = ns.BIS_MIN_LEVEL  -- also a cheap cut before scoring: nothing below competes at 60
local MIN_QUALITY = 2
local TWO_SLOTS = { FINGER = true, TRINKET = true }

local bisResult       -- [tierKey][itemID] = { spec, spec, ... }; spec = { class, key, label }
local bisGen, builtGen, building = 0, -1, nil

local lastChange = 0  -- GetTime() of the last data change
local QUIET = 30      -- seconds without changes before a stale result is rebuilt (sources shared
                      -- by the realm arrive all the time; one rebuild per burst, not per source)
local rebuildTimer

function ns:InvalidateBis()
    bisGen = bisGen + 1
    lastChange = GetTime and GetTime() or 0
    dungeonNames = nil
    tierEpoch = tierEpoch + 1  -- tierSets/tierRank stay for lookups until the rebuild replaces them
    reachCache = {}
end

-- Keeps the best two entries (score order, lower item ID first on ties).
local function offer(top, entry)
    local a, b = top[1], top[2]
    if not a or entry.score > a.score or (entry.score == a.score and entry.id < a.id) then
        top[1], top[2] = entry, a
    elseif not b or entry.score > b.score or (entry.score == b.score and entry.id < b.id) then
        top[2] = entry
    end
end

-- Winners of one tier's slot tops for one spec: { [itemID] = true }.
local function winners(tops, setup)
    local out = {}
    local function add(e) if e then out[e.id] = true end end
    for group, top in pairs(tops) do
        if TWO_SLOTS[group] then
            add(top[1]); add(top[2])
        elseif group ~= "MAINHAND" and group ~= "OFFHAND" and group ~= "TWOHAND" then
            add(top[1])
        end
    end
    local mh, oh, th = tops.MAINHAND or {}, tops.OFFHAND or {}, tops.TWOHAND or {}
    if setup == "dual" then
        add(mh[1])
        -- One unique weapon can't fill both hands: the next best off hand then.
        local off = oh[1]
        if off and mh[1] and off.id == mh[1].id and off.item.u then off = oh[2] end
        add(off)
    elseif th[1] and th[1].score >= (mh[1] and mh[1].score or 0) + (oh[1] and oh[1].score or 0) then
        add(th[1])  -- a two-hander beats one hand plus off hand
    else
        add(mh[1]); add(oh[1])
    end
    return out
end

-- One spec's BiS in every tier, added to `result`.
local function buildSpec(self, candidates, class, spec, result)
    local weights = self:GetWeights(class, spec.key, BIS_LEVEL)
    local ctx = { class = class, spec = spec.key, role = spec.role or "MELEE", level = BIS_LEVEL }
    local setup = self:WeaponSetup(class, spec.key, BIS_LEVEL)
    local tops = { {}, {}, {} }  -- per tier rank: group -> { best, second }
    for _, c in ipairs(candidates) do
        local item = c.item
        local groups = self:GroupsForItem(item, setup)
        if groups and self:IsUsable(item, class, BIS_LEVEL)
            and ns.WeaponTypeAllowed(item, class, spec.key, BIS_LEVEL) then
            local score = self:Score(item, weights, ctx)
            local statsOk, armorOk, roleOk = self:IsSuitable(item, weights, ctx, score)
            if score > 0 and statsOk and armorOk and roleOk then
                local entry = { id = c.id, item = item, score = score }
                -- Two-handers compete against main hand + off hand together (see winners).
                if item.eq == "INVTYPE_2HWEAPON" then groups = { "TWOHAND" } end
                for rank = c.rank, 3 do
                    for _, group in ipairs(groups) do
                        local top = tops[rank][group]
                        if not top then top = {}; tops[rank][group] = top end
                        offer(top, entry)
                    end
                end
            end
        end
    end
    local ref = { class = class, key = spec.key, label = spec.label }
    for rank, tierKey in ipairs(TIER_KEYS) do
        local byItem = result[tierKey]
        for id in pairs(winners(tops[rank], setup)) do
            local list = byItem[id]
            if not list then list = {}; byItem[id] = list end
            list[#list + 1] = ref
        end
    end
end

-- Runs the whole build; yields after each spec when run as a coroutine.
local function buildAll(self, async)
    local ranks = tierRank
    if not tierSets or tierBuilt ~= tierEpoch then _, ranks = buildTiers(self, async and coroutine.yield or nil) end
    local candidates = {}
    for id, rank in pairs(ranks) do
        local item = self:GetItem(id)
        if (item.q or 1) >= MIN_QUALITY and ns.EffectiveLevel(item) >= MIN_LEVEL then
            candidates[#candidates + 1] = { id = id, item = item, rank = rank }
        end
    end
    table.sort(candidates, function(a, b) return a.id < b.id end)  -- same result whatever pairs() order
    local result = { PRE = {}, MC = {}, BWL = {} }
    for _, class in ipairs(ns.CLASS_LIST) do
        for _, spec in ipairs(self:GetSpecs(class)) do
            buildSpec(self, candidates, class, spec, result)
            if async then coroutine.yield() end
        end
    end
    return result
end

-- Builds the BiS tables now (sync, tests and /gg) or one spec per frame.
function ns:BuildBis(sync)
    local gen = bisGen
    if sync then
        building = nil
        bisResult, builtGen = buildAll(self, false), gen
        return bisResult
    end
    if building then return nil end
    local co = coroutine.create(function() return buildAll(self, true) end)
    building = co
    local function step()
        if building ~= co then return end           -- replaced by a sync build
        local ok, result = coroutine.resume(co)
        if not ok then
            building = nil
            builtGen = gen  -- don't retry the same failing build on every tooltip
            if not self.bisErrorShown then self.bisErrorShown = true; ns.Print("BiS build error: " .. tostring(result)) end
            return
        end
        if coroutine.status(co) == "dead" then
            building = nil
            bisResult, builtGen = result, gen
            if bisGen ~= gen then self:BuildBis()  -- data changed meanwhile: once more
            elseif self.RefreshUI then pcall(self.RefreshUI, self) end  -- the content tier filter uses it
        else
            C_Timer.After(0, step)
        end
    end
    step()
    return nil
end

-- The current BiS tables (possibly from before the latest data change while a rebuild runs), or
-- nil before the first build finishes. Starts a build when stale.
function ns:GetBis()
    if builtGen ~= bisGen and not building then
        local wait = QUIET - ((GetTime and GetTime() or 0) - lastChange)
        if not bisResult or wait <= 0 or not (C_Timer and C_Timer.After) then
            self:BuildBis()
        elseif not rebuildTimer then  -- keep the last tables a little longer; rebuild once it's quiet
            rebuildTimer = true
            C_Timer.After(wait, function()
                rebuildTimer = nil
                if builtGen ~= bisGen and not building then ns:BuildBis() end
            end)
        end
    end
    return bisResult
end

-- { { class, key, label, tiers = { "PRE", "MC" } }, ... } for an item, or nil.
function ns:BisFor(id)
    local bis = self:GetBis()
    if not bis then return nil end
    local out, byRef = nil, {}
    for _, tierKey in ipairs(TIER_KEYS) do
        for _, ref in ipairs(bis[tierKey][id] or {}) do
            local e = byRef[ref]
            if not e then
                e = { class = ref.class, key = ref.key, label = ref.label, tiers = {} }
                byRef[ref] = e
                out = out or {}
                out[#out + 1] = e
            end
            e.tiers[#e.tiers + 1] = tierKey
        end
    end
    return out
end

-- Whether the item is best in slot for one spec in a tier. nil while the first build runs.
function ns:IsBisFor(id, tierKey, class, specKey)
    local bis = self:GetBis()
    if not bis then return nil end
    for _, ref in ipairs(bis[tierKey] and bis[tierKey][id] or {}) do
        if ref.class == class and ref.key == specKey then return true end
    end
    return false
end

local MAX_SPECS = 6

-- "BiS: Fury Warrior (MC), Holy Paladin (Pre-raid, MC)" (class colored), or nil.
function ns:BisTooltipText(id)
    local list = self:BisFor(id)
    if not list then return nil end
    local parts = {}
    for i, e in ipairs(list) do
        if i > MAX_SPECS then
            parts[#parts + 1] = string.format("|cff999999and %d more|r", #list - MAX_SPECS)
            break
        end
        local tiers = {}
        for _, t in ipairs(e.tiers) do tiers[#tiers + 1] = TIER_BY_KEY[t].label end
        parts[#parts + 1] = string.format("%s%s %s|r (%s)", self:ClassColorHex(e.class), e.label,
            self:ClassName(e.class), table.concat(tiers, ", "))
    end
    return "BiS: " .. table.concat(parts, ", ")
end
