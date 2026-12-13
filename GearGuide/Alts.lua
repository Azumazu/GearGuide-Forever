local _, ns = ...

---------------------------------------------------------------------------
-- Your other characters. Each character's gear, class, spec and level are remembered account-wide
-- (GearGuideDB.alts) whenever they change, so item tooltips can say who else the item is an
-- upgrade for ("Also an upgrade for: Bob (Warrior) +5.2"). Same realm and faction only: the
-- characters you can mail an item to. Worked out like a party member's gain (Party.Gain).
-- Public: ns:SaveAlt(), ns:AltGains(link) -> { {name, class, gain}, ... }, ns:AltList(),
--         ns:ForgetAlt(key)
---------------------------------------------------------------------------
local MAX_SHOWN = 3
local SAVE_DELAY = 2   -- seconds: a gear set swap is one save, not one per slot

local Plain = ns.Plain

local function alts()
    GearGuideDB.alts = type(GearGuideDB.alts) == "table" and GearGuideDB.alts or {}
    return GearGuideDB.alts
end

local function realm() return Plain(GetRealmName and GetRealmName()) or "" end
local function faction() return Plain(UnitFactionGroup and UnitFactionGroup("player")) or "" end
local function myKey()
    local name = Plain(UnitName("player"))
    return name and (name .. "-" .. realm()) or nil
end

local gainCache = {}  -- [link .. "\001" .. key] = gain or false; cleared when any character saves

-- This character, as it is now.
function ns:SaveAlt()
    local key = myKey()
    if not key or not GearGuideDB then return end
    local links, any = {}, false
    for _, slot in ipairs(ns.SIM_SLOTS or {}) do
        local link = ns.SimItemString and ns.SimItemString(GetInventoryItemLink("player", slot))
        if link then links[slot] = link; any = true end
    end
    -- At logout the game has already emptied the inventory: a read with no gear at all keeps the
    -- gear remembered earlier in the session instead of wiping it.
    local old = alts()[key]
    if not any and type(old) == "table" and type(old.links) == "table" then links = old.links end
    alts()[key] = {
        name = Plain(UnitName("player")), realm = realm(), faction = faction(),
        class = self:GetPlayerClass(), spec = self:GetPlayerSpec(),
        level = Plain(UnitLevel("player")) or 1, links = links, at = time(),
    }
    wipe(gainCache)
end

-- The other characters you could mail to (same realm and faction), by name.
function ns:AltList(everyone)
    local out, me, r, f = {}, myKey(), realm(), faction()
    for key, a in pairs(alts()) do
        if type(a) == "table" and key ~= me and (everyone or (a.realm == r and a.faction == f)) then
            out[#out + 1] = { key = key, name = a.name or key, class = a.class, level = a.level, alt = a }
        end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
end

function ns:ForgetAlt(key)
    alts()[key] = nil
    wipe(gainCache)
end

-- Who else the item is an upgrade for, best gain first.
function ns:AltGains(link)
    link = Plain(link)
    if type(link) ~= "string" or not (ns.Party and ns.Party.Gain) then return {} end
    local item = ns.Party.ItemFor(link)
    if not (item and item.eq and ns.EQUIPLOC_GROUP[item.eq]) then return {} end
    local out = {}
    for _, a in ipairs(self:AltList()) do
        -- No gear on record (saved by an older version at logout): every item would look like an
        -- upgrade, so the character is left out until its next login saves what it wears.
        if type(a.alt.links) == "table" and next(a.alt.links) ~= nil then
            local ck = link .. "\001" .. a.key
            local gain = gainCache[ck]
            if gain == nil then
                local ok, g = pcall(ns.Party.Gain, item, a.alt.class, a.alt.spec, a.alt.level, a.alt.links)
                gain = (ok and g and g > 0.05) and g or false
                gainCache[ck] = gain
            end
            if gain then out[#out + 1] = { name = a.name, class = a.class, gain = gain } end
        end
    end
    table.sort(out, function(x, y) return x.gain > y.gain end)
    return out
end

-- Tooltip lines (Tooltip.lua's item post-call). Returns true when it added any.
function ns:AddAltLines(tip, link)
    if GearGuideDB and GearGuideDB.tipAlts == false then return false end
    local list = self:AltGains(link)
    if #list == 0 then return false end
    local parts = {}
    for i = 1, math.min(#list, MAX_SHOWN) do
        local a = list[i]
        parts[#parts + 1] = (a.class and ns:ClassColorHex(a.class) or "|cffffffff") .. a.name .. "|r "
            .. ns.Skin:Hex("upgrade") .. string.format("+%.1f", a.gain) .. "|r"
    end
    if #list > MAX_SHOWN then parts[#parts + 1] = string.format("+%d more", #list - MAX_SHOWN) end
    tip:AddLine("Also an upgrade for: " .. table.concat(parts, ", "), 0.75, 0.75, 0.75, true)
    return true
end

---------------------------------------------------------------------------
-- Saving: at login, and when gear, level or talents change (a little later, once things settle).
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local pending = false
local function scheduleSave()
    if pending then return end
    pending = true
    C_Timer.After(SAVE_DELAY, function() pending = false; pcall(ns.SaveAlt, ns) end)
end
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_LOGOUT" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then pcall(ns.SaveAlt, ns) return end
    if event == "PLAYER_LOGIN" then
        C_Timer.After(5, function() pcall(ns.SaveAlt, ns) end)  -- spec and gear are known by then
        return
    end
    scheduleSave()
end)
