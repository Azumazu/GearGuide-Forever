local _, ns = ...

---------------------------------------------------------------------------
-- Equip the simulator's set (Build menu > "Equip this set"): puts on every piece of the set you
-- carry in your bags or wear in another slot (rings and trinkets swap sides). Out of combat only.
-- The game moves items one at a time and locks them while they move, so this takes one step per
-- tick and looks at bags and slots again each time. Items that would bind when worn are left for
-- you to put on yourself (the game would ask first); pieces you don't carry are listed.
-- Public: ns:EquipSet(slots) -> ok, message; ns:IsEquipping()
---------------------------------------------------------------------------
local TICK, MAX_TICKS, MAX_TRIES = 0.2, 150, 3
local BIND_ON_EQUIP = 2  -- GetItemInfo's bindType

local Plain = ns.Plain
local C = C_Container

local function numSlots(bag)
    if C and C.GetContainerNumSlots then return C.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function bagLink(bag, slot)
    if C and C.GetContainerItemLink then return Plain(C.GetContainerItemLink(bag, slot)) end
    return GetContainerItemLink and Plain(GetContainerItemLink(bag, slot))
end
local function bagLocked(bag, slot)
    if C and C.GetContainerItemInfo then
        local info = C.GetContainerItemInfo(bag, slot)
        return type(info) == "table" and Plain(info.isLocked) == true
    end
    if GetContainerItemInfo then return select(3, GetContainerItemInfo(bag, slot)) and true or false end
    return false
end
local function pickupBag(bag, slot)
    if C and C.PickupContainerItem then C.PickupContainerItem(bag, slot) else PickupContainerItem(bag, slot) end
end

-- "item:id:enchant:gems...:suffix:..." -> id, suffix. Enchants and gems don't make another item.
local function itemKey(s)
    s = ns.SimItemString and ns.SimItemString(s) or s
    if type(s) ~= "string" then return nil end
    local body = s:match("item:([^|]*)")
    if not body then return nil end
    local f, i = {}, 0
    for v in (body .. ":"):gmatch("([^:]*):") do
        i = i + 1; f[i] = v
        if i >= 7 then break end
    end
    if not tonumber(f[1]) then return nil end
    return f[1] .. ":" .. (tonumber(f[7]) or 0)
end
ns.EquipItemKey = itemKey  -- (tests)

local function worn(slot) return Plain(GetInventoryItemLink("player", slot)) end

local function bindsWhenWorn(link, bag, slot)
    local getInfo = ns.GetItemInfo or GetItemInfo  -- (not `a and f() or g()`: that keeps one value)
    local bindType = select(14, getInfo(link))
    if bindType ~= BIND_ON_EQUIP then return false end
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, bound = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, slot))
        if ok then return not Plain(bound) end
    end
    return true  -- can't tell: the game would ask, so leave it to the player
end

local run  -- the job in progress

local function display(link)
    local _, full = ns.GetItemInfo(link)
    return full or link
end

local function finish(stopped)
    if run and run.ticker then run.ticker:Cancel() end
    local r = run
    run = nil
    if not r then return end
    local put, missing, binds, failed = 0, {}, {}, {}
    for _, slot in ipairs(ns.SIM_SLOTS) do
        local want = r.slots[slot]
        if want then
            if itemKey(worn(slot)) == itemKey(want) then
                if r.before[slot] ~= itemKey(want) then put = put + 1 end  -- (a ring swap fixes two slots)
            elseif r.binds[slot] then binds[#binds + 1] = display(want)
            elseif r.missing[slot] then missing[#missing + 1] = display(want)
            else failed[#failed + 1] = display(want) end
        end
    end
    local msg = stopped or (put > 0 and string.format("Equipped %d piece%s of the set.", put, put == 1 and "" or "s")
        or "You already wear everything of the set you carry.")
    if #missing > 0 then msg = msg .. " Not in your bags: " .. table.concat(missing, ", ") .. "." end
    if #binds > 0 then msg = msg .. " Binds when worn, put it on yourself: " .. table.concat(binds, ", ") .. "." end
    if #failed > 0 then msg = msg .. " Couldn't put on: " .. table.concat(failed, ", ") .. "." end
    ns.Print(msg)
    if r.done then r.done(msg) end
end

-- One move: the first slot that doesn't have its piece yet, from another slot or from the bags.
local function step()
    local r = run
    if not r then return end
    r.ticks = r.ticks + 1
    if InCombatLockdown and InCombatLockdown() then finish("Stopped: you entered combat.") return end
    if r.ticks > MAX_TICKS then finish("Stopped: the game didn't move the items.") return end
    if CursorHasItem and CursorHasItem() then
        -- The last move didn't take (the slot refused it): put it back and give up on that slot.
        ClearCursor()
        if r.last then r.tries[r.last] = MAX_TRIES end
        return
    end
    for _, slot in ipairs(ns.SIM_SLOTS) do
        local want = r.slots[slot]
        local wantKey = want and itemKey(want)
        if wantKey and itemKey(worn(slot)) ~= wantKey and not r.missing[slot] and not r.binds[slot]
            and (r.tries[slot] or 0) < MAX_TRIES then
            if IsInventoryItemLocked and IsInventoryItemLocked(slot) then return end  -- still moving
            -- Worn in another slot that doesn't want it there (a ring on the other hand)?
            for _, other in ipairs(ns.SIM_SLOTS) do
                if other ~= slot and itemKey(worn(other)) == wantKey
                    and not (r.slots[other] and itemKey(r.slots[other]) == wantKey) then
                    if IsInventoryItemLocked and IsInventoryItemLocked(other) then return end
                    PickupInventoryItem(other)
                    PickupInventoryItem(slot)
                    r.tries[slot], r.last = (r.tries[slot] or 0) + 1, slot
                    return
                end
            end
            -- In the bags?
            for bag = 0, (NUM_BAG_SLOTS or 4) do
                for bs = 1, numSlots(bag) do
                    local link = bagLink(bag, bs)
                    if link and itemKey(link) == wantKey then
                        if bagLocked(bag, bs) then return end
                        if bindsWhenWorn(link, bag, bs) then r.binds[slot] = true return end
                        pickupBag(bag, bs)
                        PickupInventoryItem(slot)
                        r.tries[slot], r.last = (r.tries[slot] or 0) + 1, slot
                        return
                    end
                end
            end
            r.missing[slot] = true
        end
    end
    finish()
end

function ns:IsEquipping() return run ~= nil end

-- slots: { [inventory slot] = item string } (the simulator's set). done(msg): called at the end.
function ns:EquipSet(slots, done)
    if run then return nil, "Already equipping a set." end
    if InCombatLockdown and InCombatLockdown() then return nil, "Gear can't be changed in combat." end
    if CursorHasItem and CursorHasItem() then return nil, "Put down the item on your cursor first." end
    local any = false
    for _ in pairs(slots or {}) do any = true break end
    if not any then return nil, "The set is empty." end
    local before = {}
    for _, slot in ipairs(ns.SIM_SLOTS) do before[slot] = itemKey(worn(slot)) end
    run = { slots = slots, tries = {}, missing = {}, binds = {}, before = before, ticks = 0, done = done }
    if C_Timer and C_Timer.NewTicker then
        run.ticker = C_Timer.NewTicker(TICK, step)
    else
        while run do step() end
    end
    return true
end
