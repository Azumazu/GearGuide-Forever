local _, ns = ...

---------------------------------------------------------------------------
-- Auction house prices, seen by you: whatever the auction house shows you (your searches, browsing)
-- is saved, and a full scan reads every auction at once (the game allows that every 15 minutes):
-- automatically when the auction house opens, or with the "Scan prices" button above its window.
-- The lowest buyout per item is kept, per realm and faction, with the time it was seen. Item
-- tooltips of tradeable items show it: "Auction house: 12g 50s (2 h ago)".
-- With another price addon loaded (Auctionator, TSM...) its tooltip price is the one shown, and the
-- automatic scan leaves the game's one full scan per 15 minutes to it.
-- Works with both auction house APIs: C_AuctionHouse (browse, search and ReplicateItems) and the
-- older QueryAuctionItems / GetAuctionItemInfo one.
-- Public: ns:AuctionPrice(id) -> copper, seenAt (or nil); ns:ScanAuctionHouse(auto) -> ok, message;
-- ns:OtherPriceAddon() -> its folder name, or nil
---------------------------------------------------------------------------
local CHUNK = 400            -- auctions read per frame in a full scan
local SCAN_WAIT = 60         -- seconds to wait for the full scan's data (the game may refuse quietly)
local SCAN_GAP = 15 * 60     -- the game's limit: one full scan per 15 minutes
local AUTO_DELAY = 1         -- seconds after the auction house opens before the automatic scan
local BIND_ON_PICKUP, BIND_QUEST = 1, 4  -- GetItemInfo's bindType: these never reach the auction house
-- Addons that put auction prices on item tooltips (folder names).
local PRICE_ADDONS = { "Auctionator", "TradeSkillMaster", "Auc-Advanced", "aux-addon", "OribosExchange",
    "AuctionLite", "Auctipus" }

local Plain = ns.Plain
local AH = C_AuctionHouse
local modern = AH and AH.ReplicateItems and AH.GetReplicateItemInfo and true or false

local function realmKey()
    local realm = Plain(GetRealmName and GetRealmName()) or "?"
    local faction = Plain(UnitFactionGroup and UnitFactionGroup("player")) or "?"
    return realm .. "-" .. faction
end

local function prices()
    GearGuideDB.ahPrices = type(GearGuideDB.ahPrices) == "table" and GearGuideDB.ahPrices or {}
    local key = realmKey()
    GearGuideDB.ahPrices[key] = GearGuideDB.ahPrices[key] or {}
    return GearGuideDB.ahPrices[key]
end

local session  -- [itemID] = true: seen since the auction house opened (its price replaces older ones)
local scanning = false

-- The first price addon loaded, by folder name, or nil. Remembered until another addon loads.
local otherAddon  -- false: none
function ns:OtherPriceAddon()
    if otherAddon == nil then
        otherAddon = false
        local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        for _, name in ipairs(isLoaded and PRICE_ADDONS or {}) do
            local ok, loaded = pcall(isLoaded, name)
            if ok and Plain(loaded) then otherAddon = name; break end
        end
    end
    return otherAddon or nil
end

-- One auction or result: unitPrice in copper.
local function record(id, unitPrice)
    id, unitPrice = Plain(id), Plain(unitPrice)
    if type(id) ~= "number" or type(unitPrice) ~= "number" or unitPrice <= 0 then return end
    unitPrice = math.floor(unitPrice + 0.5)
    local db, now = prices(), time()
    local old = db[id]
    session = session or {}
    if session[id] and old and old[1] <= unitPrice then return end  -- a cheaper one seen already
    session[id] = true
    db[id] = { unitPrice, now }
end
ns.RecordAuctionPrice = record  -- (tests)

-- Copper and time() it was seen, or nil.
function ns:AuctionPrice(id)
    if not GearGuideDB then return nil end
    local all = GearGuideDB.ahPrices
    local e = type(all) == "table" and all[realmKey()] and all[realmKey()][id]
    if type(e) ~= "table" then return nil end
    return e[1], e[2]
end

---------------------------------------------------------------------------
-- Reading what the auction house shows
---------------------------------------------------------------------------
local function onBrowse()
    local results = AH.GetBrowseResults and AH.GetBrowseResults()
    for _, r in ipairs(type(results) == "table" and results or {}) do
        if type(r) == "table" and type(r.itemKey) == "table" then record(r.itemKey.itemID, r.minPrice) end
    end
end

local function onItemSearch(itemKey)
    if type(itemKey) ~= "table" or not AH.GetItemSearchResultInfo then return end
    local info = AH.GetItemSearchResultInfo(itemKey, 1)  -- results come cheapest first
    if type(info) == "table" then record(itemKey.itemID, info.buyoutAmount) end
end

local function onCommoditySearch(itemID)
    if not AH.GetCommoditySearchResultInfo then return end
    local info = AH.GetCommoditySearchResultInfo(itemID, 1)
    if type(info) == "table" then record(itemID, info.unitPrice) end
end

-- Older API: one page (or, after a full scan, every auction) in the "list".
local function legacyAuction(i)
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = GetAuctionItemInfo("list", i)
    count = Plain(count)
    if type(count) == "number" and count > 0 and Plain(buyout) and Plain(buyout) > 0 then
        record(itemId, Plain(buyout) / count)
    end
end

local function modernAuction(i)
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = AH.GetReplicateItemInfo(i)
    count = Plain(count)
    if type(count) == "number" and count > 0 and Plain(buyout) and Plain(buyout) > 0 then
        record(itemID, Plain(buyout) / count)
    end
end

-- Reads auctions first..last with read(i), CHUNK per frame; done(n) at the end.
local function readAll(first, last, read, done)
    local i = first
    local function step()
        local stop = math.min(last, i + CHUNK - 1)
        for k = i, stop do pcall(read, k) end
        i = stop + 1
        if i <= last and C_Timer and C_Timer.After then C_Timer.After(0, step)
        elseif i <= last then step()
        else done(last - first + 1) end
    end
    step()
end

local function scanDone(n)
    scanning = false
    local count = 0
    for _ in pairs(session or {}) do count = count + 1 end
    ns.Print(string.format("Auction house prices saved: %d auctions read, %d items priced.", n, count))
end

local fullScanPending = false

local function onLegacyList()
    local shown, total = GetNumAuctionItems("list")
    shown = Plain(shown) or 0
    if fullScanPending then
        fullScanPending = false
        readAll(1, shown, legacyAuction, scanDone)
        return
    end
    for i = 1, shown do pcall(legacyAuction, i) end
end

local function onReplicate()
    if not fullScanPending then return end
    fullScanPending = false
    local n = Plain(AH.GetNumReplicateItems()) or 0
    readAll(0, n - 1, modernAuction, scanDone)  -- replicate indexes start at 0
end

-- Full scan: every auction at once. Returns true, or nil and why not. auto: the automatic one when
-- the auction house opens, which says nothing unless it gets the list.
function ns:ScanAuctionHouse(auto)
    if not self.ahOpen then return nil, "Open the auction house first." end
    if scanning then return nil, "Already scanning." end
    if modern then
        scanning, fullScanPending = true, true
        AH.ReplicateItems()
        GearGuideDB.ahLastScan = time()
        -- Asked again within 15 minutes, the game just doesn't answer.
        local asked = GetTime()
        self.ahScanAsked = asked
        C_Timer.After(SCAN_WAIT, function()
            if fullScanPending and ns.ahScanAsked == asked then
                fullScanPending, scanning = false, false
                if auto then return end
                ns.Print("The auction house didn't send the full list: the game allows a full scan every 15 "
                    .. "minutes. Prices of what you search for are saved meanwhile.")
            end
        end)
        if auto then return true end
    else
        local canAll = false
        if CanSendAuctionQuery then canAll = select(2, CanSendAuctionQuery()) end  -- (not `a and f()`: one value)
        if not canAll then
            return nil, "The game allows a full scan every 15 minutes: try again later. Prices of what you "
                .. "search for are saved meanwhile."
        end
        scanning, fullScanPending = true, true
        QueryAuctionItems("", nil, nil, 0, nil, nil, true, false, nil)
        GearGuideDB.ahLastScan = time()
    end
    ns.Print("Scanning the auction house...")
    return true
end

-- Automatic full scan when the auction house opens: on by default, at most once per 15 minutes, and
-- not with another price addon loaded (it may want the game's one full scan for itself). Only with
-- C_AuctionHouse: Auctionator's own autoscan uses ReplicateItems the same way, while the older API's
-- full query is left to the button (a key press or click behind it).
local function autoScan()
    if not ns.ahOpen or scanning or not modern or not GearGuideDB or GearGuideDB.ahAutoScan == false
        or ns:OtherPriceAddon() then return end
    local last = GearGuideDB.ahLastScan
    if type(last) == "number" and time() - last < SCAN_GAP then return end
    ns:ScanAuctionHouse(true)
end
ns.AutoScanAuctionHouse = autoScan  -- (tests)

---------------------------------------------------------------------------
-- "Scan prices" button above the auction house window (GearGuide's own, only anchored to it)
---------------------------------------------------------------------------
local button
local function showButton()
    local ah = AuctionHouseFrame or AuctionFrame
    if not ah or not ns.Skin then return end
    if not button then
        button = ns.Skin:Button(UIParent, "GearGuide: scan prices", 150, ns.Skin.CONTROL_H)
        button:SetFrameStrata("HIGH")
        button:SetScript("OnClick", function()
            local ok, msg = ns:ScanAuctionHouse()
            if not ok and msg then ns.Print(msg) end
        end)
        button:SetScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            GameTooltip:AddLine("Scan auction house prices", 1, 1, 1)
            GameTooltip:AddLine("Reads every auction once and saves the lowest buyout per item: item "
                .. "tooltips show it. The game allows this every 15 minutes; it runs by itself when the "
                .. "auction house opens (not with another price addon), and what you search for is saved anyway.", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    button:ClearAllPoints()
    button:SetPoint("BOTTOMRIGHT", ah, "TOPRIGHT", 0, 2)
    button:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "REPLICATE_ITEM_LIST_UPDATE", "ADDON_LOADED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        otherAddon = nil  -- (a price addon may load on demand)
    elseif event == "AUCTION_HOUSE_SHOW" then
        ns.ahOpen, session = true, {}
        -- The auction house window is loaded when it first opens, maybe after this event reaches us.
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() if ns.ahOpen then pcall(showButton) end end)
            C_Timer.After(AUTO_DELAY, function() pcall(autoScan) end)
        else pcall(showButton) end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ns.ahOpen, fullScanPending, scanning = false, false, false
        if button then button:Hide() end
    elseif not GearGuideDB then
        return
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        pcall(onLegacyList)
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        pcall(onBrowse)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        pcall(onItemSearch, arg1)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        pcall(onCommoditySearch, Plain(arg1))
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        pcall(onReplicate)
    end
end)

---------------------------------------------------------------------------
-- Tooltip line (Tooltip.lua's item post-call)
---------------------------------------------------------------------------
local function ago(t)
    local s = math.max(0, time() - (t or 0))
    if s < 3600 then return string.format("%d min ago", math.max(1, math.floor(s / 60))) end
    if s < 86400 then return string.format("%d h ago", math.floor(s / 3600)) end
    local d = math.floor(s / 86400)
    return d == 1 and "1 day ago" or string.format("%d days ago", d)
end
ns.AuctionAge = ago  -- (tests)

-- "12g 50s (2 h ago)" (coin icons) for a tradeable item (link or id) with a price seen, else nil.
-- The tooltip line and the main window's "Where to get it" both use it.
function ns:AuctionPriceText(item)
    item = Plain(item)
    local id = type(item) == "number" and item or (item and ns.LinkToId(item))
    if not id then return nil end
    local bindType = select(14, ns.GetItemInfo(item))
    if bindType == BIND_ON_PICKUP or bindType == BIND_QUEST then return nil end  -- not tradeable
    local price, at = self:AuctionPrice(id)
    if not price then return nil end
    return ns.FormatPrice({ g = price }) .. " |cff999999(" .. ago(at) .. ")|r"
end

function ns:AddAuctionLine(tip, link)
    if GearGuideDB and GearGuideDB.tipAH == false then return false end
    if self:OtherPriceAddon() then return false end  -- its price is on the tooltip already
    local text = self:AuctionPriceText(link)
    if not text then return false end
    tip:AddDoubleLine("Auction house:", text, 0.75, 0.75, 0.75, 1, 1, 1)
    return true
end
