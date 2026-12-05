local _, ns = ...

---------------------------------------------------------------------------
-- Gear filters for recommendations (Settings > Recommendations) and the Gear Browser:
--   PvE / PvP: PvP gear is honor rank gear (item.hr), battleground reputation gear (item.rp: the
--     Arathi Basin, Alterac Valley and Warsong Gulch factions), gear whose every source is in a
--     battleground, and gear sold for honor (WoW: Forever's own PvP vendors, e.g. the Premier Grand
--     Marshal's weapons: Honor Points and Marks of Honor) that doesn't also drop or come from a
--     quest. Everything else is PvE.
--   Professions: crafted gear only from professions this character has (or none at all). An item
--     that also drops, is sold or rewarded somewhere stays; only gear you could only craft goes.
-- Professions are matched by skill line ID (Blacksmithing = 164...), the same in every language.
---------------------------------------------------------------------------

-- Reputations whose gear is PvP gear: League of Arathor / The Defilers, Stormpike Guard /
-- Frostwolf Clan, Silverwing Sentinels / Warsong Outriders.
ns.PVP_REPUTATIONS = { [509] = true, [510] = true, [729] = true, [730] = true, [889] = true, [890] = true }
-- Battlegrounds by area ID (sources store an area ID or, learned in game, a name).
local BG_AREAS = { 2597, 3277, 3358 }  -- Alterac Valley, Warsong Gulch, Arathi Basin
local BG_NAMES = { ["Alterac Valley"] = true, ["Warsong Gulch"] = true, ["Arathi Basin"] = true }

local bgNames
local function isBattleground(z)
    if type(z) == "number" then
        for _, id in ipairs(BG_AREAS) do if id == z then return true end end
        return false
    end
    if type(z) ~= "string" then return false end
    if not bgNames then  -- English names, plus the client's own (localized) ones
        bgNames = {}
        for n in pairs(BG_NAMES) do bgNames[n] = true end
        for _, id in ipairs(BG_AREAS) do
            local n = ns.ZoneName(id)
            if n then bgNames[n] = true end
        end
    end
    return bgNames[z] == true
end

-- A vendor price paid in honor: Honor Points, any "... Mark of Honor".
local function costsHonor(p)
    if type(p) ~= "table" then return false end
    if p.honor then return true end
    for _, cost in ipairs(p.c or {}) do
        if type(cost.n) == "string" and cost.n:lower():find("honor", 1, true) then return true end
    end
    return false
end
ns.CostsHonor = costsHonor  -- (tests)

local pvpCache = {}  -- [id] = true/false; cleared with the source indexes (new sources can change it)
function ns:InvalidateGearKinds() wipe(pvpCache) end

function ns:IsPvPGear(id, item)
    local cached = pvpCache[id]
    if cached ~= nil then return cached end
    item = item or self:GetItem(id)
    local pvp = false
    if item then
        if item.hr or (item.rp and ns.PVP_REPUTATIONS[item.rp[1]]) then
            pvp = true
        else
            -- Every source in a battleground or at a vendor that wants honor for it (a vendor whose
            -- price isn't known yet doesn't count against it: another one's price says enough).
            local sources = self:GetSources(id)
            if sources and #sources > 0 then
                local honor, other = false, false
                for _, s in ipairs(sources) do
                    if s.t == "vendor" and not isBattleground(s.z) then
                        if costsHonor(self:GetVendorPrice(id, s.n)) then honor = true end
                    elseif not isBattleground(s.z) then
                        other = true
                        break
                    end
                end
                local allBg = true
                for _, s in ipairs(sources) do
                    if not isBattleground(s.z) then allBg = false break end
                end
                pvp = allBg or (honor and not other)
            end
        end
    end
    pvpCache[id] = pvp
    return pvp
end

-- "pve" / "pvp" / "both": does the item pass?
function ns:PassesGearKind(id, item, kind)
    if kind == "pve" then return not self:IsPvPGear(id, item) end
    if kind == "pvp" then return self:IsPvPGear(id, item) end
    return true
end

---------------------------------------------------------------------------
-- Professions
---------------------------------------------------------------------------
-- English profession names (as the build writes them in crafted sources) -> skill line ID.
ns.PROFESSION_SKILL_LINES = {
    Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Leatherworking = 165,
    Tailoring = 197, Jewelcrafting = 755, Inscription = 773, Cooking = 185, ["First Aid"] = 129,
    Fishing = 356, Mining = 186, Herbalism = 182, Skinning = 393,
}

-- "Leatherworking (Pattern: Fine Leather Boots)" -> 165 (also a bare "Leatherworking").
function ns.CraftSkillLine(sourceName)
    if type(sourceName) ~= "string" then return nil end
    local prof = sourceName:match("^(.-)%s*%(") or sourceName
    return ns.PROFESSION_SKILL_LINES[prof]
end

local myProfessions  -- { [skill line] = true }, or false when the client tells us nothing

local function readProfessions()
    local known, any = {}, false
    -- Modern clients (WoW: Forever): GetProfessions -> GetProfessionInfo (7th return: skill line).
    if GetProfessions and GetProfessionInfo then
        local list = { GetProfessions() }
        for i = 1, select("#", GetProfessions()) do
            local index = list[i]
            if index then
                local _, _, _, _, _, _, skillLine = GetProfessionInfo(index)
                if type(skillLine) == "number" then known[skillLine] = true; any = true end
            end
        end
    end
    -- Classic-style skill list (C_SkillInfo, else GetSkillLineInfo by name).
    if not any and C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
        for i = 1, C_SkillInfo.GetNumSkillLines() or 0 do
            local info = C_SkillInfo.GetSkillLineInfo(i)
            if info and not info.isHeader and info.skillID then known[info.skillID] = true; any = true end
        end
    end
    if not any and GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() or 0 do
            local name, isHeader = GetSkillLineInfo(i)
            local line = not isHeader and ns.PROFESSION_SKILL_LINES[name]
            if line then known[line] = true; any = true end
        end
    end
    return any and known or false
end

-- The skill lines this character has ({ [id] = true }), or nil if the client can't say.
function ns:PlayerProfessions()
    if myProfessions == nil then myProfessions = readProfessions() end
    return myProfessions or nil
end

-- "all" / "mine" / "none": does an item pass the crafted-gear filter? Only gear whose every source
-- is crafting can fail: anything you can also loot, buy or earn stays.
function ns:PassesCraftFilter(id, filter)
    if filter ~= "mine" and filter ~= "none" then return true end
    local sources = self:GetSources(id)
    if not sources or #sources == 0 then return true end
    local mine = filter == "mine" and self:PlayerProfessions()
    if filter == "mine" and not mine then return true end  -- can't tell: don't hide anything
    for _, s in ipairs(sources) do
        if s.t ~= "craft" then return true end
        if filter == "mine" then
            local line = ns.CraftSkillLine(s.n)
            if not line or mine[line] then return true end  -- unknown profession: keep it
        end
    end
    return false
end

-- Learning or dropping a profession changes what's recommended.
local ev = CreateFrame("Frame")
for _, e in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function()
    local before = myProfessions
    myProfessions = readProfessions()
    local changed = type(before) ~= type(myProfessions)
    if not changed and before and myProfessions then
        for k in pairs(before) do if not myProfessions[k] then changed = true end end
        for k in pairs(myProfessions) do if not before[k] then changed = true end end
    end
    if changed and GearGuideDB and GearGuideDB.craftFilter == "mine" and ns.RequestRefresh then
        ns:RequestRefresh()
    end
end)
